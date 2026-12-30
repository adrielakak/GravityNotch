//
//  MusicVisualizer.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 02/08/24.
//  Apple-style 6-bar real-time FFT spectrum (adaptive AGC + transient response) rendered natively in SwiftUI Canvas.
//

import Accelerate
import AppKit
import Combine
import CoreAudio
import Defaults
import SwiftUI

// MARK: - Real-Time System Audio FFT Analyzer (macOS 14.2+)

@available(macOS 14.2, *)
private final class SystemAudioSpectrumAnalyzer: @unchecked Sendable {
    static let shared = SystemAudioSpectrumAnalyzer()
    static let bandCount = 6

    /// Leaf lock protecting ONLY `consumers`. Never hold across CoreAudio HAL calls or queue syncs.
    private let consumersLock = NSLock()
    private var consumers: [UUID: ([Double]?) -> Void] = [:]

    /// Serial queue owning all CoreAudio tap / aggregate-device / IOProc lifecycle off the main thread.
    private let controlQueue = DispatchQueue(
        label: "theboringteam.boringnotch.audioSpectrum.control",
        qos: .userInitiated
    )

    private let processingQueue = DispatchQueue(
        label: "theboringteam.boringnotch.audioSpectrum",
        qos: .userInteractive
    )

    // CoreAudio handles (accessed ONLY on controlQueue)
    private var tapID: AudioObjectID = kAudioObjectUnknown
    private var aggregateDeviceID: AudioObjectID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private var isRunning = false
    private var isUnavailable = false
    private var pendingStopWorkItem: DispatchWorkItem?

    // Audio format & FFT state (accessed only on processingQueue)
    private let fftSize = 2048
    private let log2n: vDSP_Length = 11 // 2^11 = 2048 (~23.4 Hz bin resolution at 48 kHz)
    private var sampleRate: Double = 48_000
    private var channelCount: Int = 1
    private var isNonInterleaved: Bool = false

    private var fftSetup: FFTSetup?
    private var hannWindow: [Float]
    private var ringBuffer: [Float]
    private var ringWriteIndex = 0
    private var samplesSinceLastFFT = 0
    private var fftInput: [Float]
    private var splitReal: [Float]
    private var splitImag: [Float]
    private var magnitudes: [Float]

    // 6-band dynamic state (accessed only on processingQueue)
    private var smoothedBands: [Float] = Array(repeating: 0, count: 6)
    private var previousLinear: [Float] = Array(repeating: 0, count: 6)
    private var bandRollingPeakDB: [Float] = [-16, -16, -18, -20, -22, -24]
    private var rollingPeakDB: Float = -16.0
    private var lastDispatchTime: CFAbsoluteTime = 0
    private let minDispatchInterval: CFAbsoluteTime = 1.0 / 60.0
    private let lowPowerMinDispatchInterval: CFAbsoluteTime = 1.0 / 20.0
    /// Owned strictly by `processingQueue` (never guarded by `consumersLock`).
    private var isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var powerStateObserver: NSObjectProtocol?
    private var settingCancellable: AnyCancellable?

    // 6 logarithmic music bands (Hz) ordered left -> right with crisp separation
    private let bandRanges: [(low: Float, high: Float)] = [
        (35, 110),      // 0: Sub / Kick
        (110, 260),     // 1: Bass / Punch
        (260, 620),     // 2: Low-Mids / Snare body
        (620, 1_550),   // 3: Mids / Vocals
        (1_550, 3_900), // 4: High-Mids / Presence
        (3_900, 12_500) // 5: Treble / Air / Hi-Hats
    ]

    // Pink-noise tilt compensation so every bar reaches full height independently
    private let bandGains: [Float] = [0.80, 1.20, 1.80, 2.65, 3.85, 5.60]

    // Balanced band distribution so outer bars jump independently just like Apple's Live Activity waveform
    private let visualBandOrder: [Int] = [0, 3, 1, 4, 2, 5]

    private init() {
        hannWindow = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&hannWindow, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))

        ringBuffer = [Float](repeating: 0, count: fftSize)
        fftInput = [Float](repeating: 0, count: fftSize)
        splitReal = [Float](repeating: 0, count: fftSize / 2)
        splitImag = [Float](repeating: 0, count: fftSize / 2)
        magnitudes = [Float](repeating: 0, count: fftSize / 2)
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        powerStateObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            let enabled = ProcessInfo.processInfo.isLowPowerModeEnabled
            self?.processingQueue.async { [weak self] in
                self?.isLowPowerMode = enabled
            }
        }
        settingCancellable = Defaults.publisher(.realAudioSpectrogram, options: [])
            .sink { [weak self] change in
                guard let self else { return }
                if change.newValue && !change.oldValue {
                    // Explicit user retry after toggling OFF -> ON
                    self.controlQueue.async { [weak self] in
                        self?.isUnavailable = false
                    }
                } else if !change.newValue {
                    self.controlQueue.async { [weak self] in
                        guard let self else { return }
                        self.pendingStopWorkItem?.cancel()
                        self.pendingStopWorkItem = nil
                        self.stopCaptureOnControlQueue()
                    }
                }
            }
    }

    deinit {
        settingCancellable?.cancel()
        settingCancellable = nil
        if let powerStateObserver {
            NotificationCenter.default.removeObserver(powerStateObserver)
        }
        pendingStopWorkItem?.cancel()
        stopCaptureOnControlQueue()
        if let setup = fftSetup {
            vDSP_destroy_fftsetup(setup)
        }
    }

    private func setConsumer(id: UUID, handler: @escaping ([Double]?) -> Void) {
        consumersLock.lock()
        consumers[id] = handler
        consumersLock.unlock()
    }

    private func deleteConsumer(id: UUID) -> Bool {
        consumersLock.lock()
        consumers.removeValue(forKey: id)
        let becameEmpty = consumers.isEmpty
        consumersLock.unlock()
        return becameEmpty
    }

    private func hasAnyConsumers() -> Bool {
        consumersLock.lock()
        let nonEmpty = !consumers.isEmpty
        consumersLock.unlock()
        return nonEmpty
    }

    private func snapshotHandlers() -> [([Double]?) -> Void] {
        consumersLock.lock()
        let activeHandlers = Array(consumers.values)
        consumersLock.unlock()
        return activeHandlers
    }

    private func notifyFallbackToAllConsumers() {
        let activeHandlers = snapshotHandlers()
        guard !activeHandlers.isEmpty else { return }
        DispatchQueue.main.async {
            for handler in activeHandlers {
                handler(nil)
            }
        }
    }

    /// Registers a visualizer consumer without blocking the calling (main) thread.
    /// Handler receives `nil` if tap creation fails or system audio permission is denied.
    func addConsumer(id: UUID, handler: @escaping ([Double]?) -> Void) {
        setConsumer(id: id, handler: handler)
        controlQueue.async { [weak self] in
            self?.ensureStartedOnControlQueue()
        }
    }

    func removeConsumer(id: UUID) {
        let becameEmpty = deleteConsumer(id: id)
        guard becameEmpty else { return }
        controlQueue.async { [weak self] in
            self?.scheduleStopIfIdleOnControlQueue()
        }
    }

    func stopImmediatelyIfIdle() {
        guard !hasAnyConsumers() else { return }
        controlQueue.async { [weak self] in
            guard let self else { return }
            self.pendingStopWorkItem?.cancel()
            self.pendingStopWorkItem = nil
            guard !self.hasAnyConsumers() else { return }
            self.stopCaptureOnControlQueue()
        }
    }

    private func scheduleStopIfIdleOnControlQueue() {
        pendingStopWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingStopWorkItem = nil
            guard !self.hasAnyConsumers() else { return }
            self.stopCaptureOnControlQueue()
        }
        pendingStopWorkItem = workItem
        // Debounce teardown by 5.0s so brief notch transitions and track skips reuse the existing tap
        controlQueue.asyncAfter(deadline: .now() + 5.0, execute: workItem)
    }

    private func ensureStartedOnControlQueue() {
        pendingStopWorkItem?.cancel()
        pendingStopWorkItem = nil

        guard hasAnyConsumers() else { return }
        if isRunning { return }
        if isUnavailable {
            notifyFallbackToAllConsumers()
            return
        }

        let tapDescription = CATapDescription(monoGlobalTapButExcludeProcesses: [])
        tapDescription.name = "GravityNotch Audio Visualizer"
        tapDescription.isPrivate = true
        tapDescription.muteBehavior = .unmuted

        var newTapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(tapDescription, &newTapID)
        guard tapStatus == noErr, newTapID != kAudioObjectUnknown else {
            isUnavailable = true
            notifyFallbackToAllConsumers()
            return
        }
        tapID = newTapID

        // Query tap stream format for exact sample rate & channel layout
        var detectedRate: Double = 48_000
        var detectedChannels: Int = 1
        var detectedNonInterleaved = false
        var asbd = AudioStreamBasicDescription()
        var propertySize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var formatAddress = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(newTapID, &formatAddress, 0, nil, &propertySize, &asbd) == noErr {
            if asbd.mSampleRate > 0 {
                detectedRate = asbd.mSampleRate
            }
            detectedChannels = max(1, Int(asbd.mChannelsPerFrame))
            detectedNonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
        }

        let aggregateUID = "theboringteam.boringnotch.audiotap.\(UUID().uuidString)"
        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "GravityNotch Audio Tap",
            kAudioAggregateDeviceUIDKey: aggregateUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapDescription.uuid.uuidString,
                    kAudioSubTapDriftCompensationKey: true
                ]
            ]
        ]

        var newAggregateID: AudioObjectID = kAudioObjectUnknown
        let aggStatus = AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &newAggregateID)
        guard aggStatus == noErr, newAggregateID != kAudioObjectUnknown else {
            AudioHardwareDestroyProcessTap(newTapID)
            tapID = kAudioObjectUnknown
            isUnavailable = true
            notifyFallbackToAllConsumers()
            return
        }
        aggregateDeviceID = newAggregateID

        // Reset DSP buffers on processingQueue BEFORE creating the IOProc (no HAL lock exists yet)
        processingQueue.sync {
            sampleRate = detectedRate
            channelCount = detectedChannels
            isNonInterleaved = detectedNonInterleaved
            ringBuffer.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
            ringWriteIndex = 0
            samplesSinceLastFFT = 0
            smoothedBands = Array(repeating: 0, count: Self.bandCount)
            previousLinear = Array(repeating: 0, count: Self.bandCount)
            bandRollingPeakDB = [-16, -16, -18, -20, -22, -24]
            rollingPeakDB = -16.0
            lastDispatchTime = 0
        }

        var newIOProcID: AudioDeviceIOProcID?
        let ioStatus = AudioDeviceCreateIOProcIDWithBlock(&newIOProcID, newAggregateID, processingQueue) { [weak self] _, inInputData, _, _, _ in
            self?.processAudioBufferList(inInputData)
        }

        guard ioStatus == noErr, let validIOProcID = newIOProcID else {
            AudioHardwareDestroyAggregateDevice(newAggregateID)
            AudioHardwareDestroyProcessTap(newTapID)
            aggregateDeviceID = kAudioObjectUnknown
            tapID = kAudioObjectUnknown
            isUnavailable = true
            notifyFallbackToAllConsumers()
            return
        }
        ioProcID = validIOProcID

        let startStatus = AudioDeviceStart(newAggregateID, validIOProcID)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(newAggregateID, validIOProcID)
            AudioHardwareDestroyAggregateDevice(newAggregateID)
            AudioHardwareDestroyProcessTap(newTapID)
            ioProcID = nil
            aggregateDeviceID = kAudioObjectUnknown
            tapID = kAudioObjectUnknown
            isUnavailable = true
            notifyFallbackToAllConsumers()
            return
        }

        isRunning = true
    }

    private func stopCaptureOnControlQueue() {
        isRunning = false

        // Called ONLY on controlQueue with ZERO locks held, so AudioDeviceStop can freely
        // drain any in-flight IOProc callback on processingQueue without deadlocking.
        if let procID = ioProcID, aggregateDeviceID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateDeviceID, procID)
            AudioDeviceDestroyIOProcID(aggregateDeviceID, procID)
            ioProcID = nil
        }

        if aggregateDeviceID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = kAudioObjectUnknown
        }

        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = kAudioObjectUnknown
        }
    }

    private func processAudioBufferList(_ bufferListPtr: UnsafePointer<AudioBufferList>) {
        let bufferList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: bufferListPtr))
        guard !bufferList.isEmpty else { return }

        if isNonInterleaved || bufferList.count > 1 {
            guard let firstData = bufferList[0].mData else { return }
            let frameCount = Int(bufferList[0].mDataByteSize) / MemoryLayout<Float>.size
            guard frameCount > 0 else { return }

            let bufferCount = bufferList.count
            let invCount = 1.0 / Float(bufferCount)

            if bufferCount == 1 {
                let samples = firstData.assumingMemoryBound(to: Float.self)
                appendMonoSamples(samples, count: frameCount)
            } else {
                for frame in 0 ..< frameCount {
                    var sum: Float = 0
                    for b in 0 ..< bufferCount {
                        if let ptr = bufferList[b].mData?.assumingMemoryBound(to: Float.self) {
                            sum += ptr[frame]
                        }
                    }
                    let mixed = sum * invCount
                    ringBuffer[ringWriteIndex] = mixed
                    ringWriteIndex = (ringWriteIndex + 1) & (fftSize - 1)
                }
                samplesSinceLastFFT += frameCount
            }
        } else {
            let audioBuffer = bufferList[0]
            guard let data = audioBuffer.mData else { return }
            let totalFloats = Int(audioBuffer.mDataByteSize) / MemoryLayout<Float>.size
            let channels = max(1, Int(audioBuffer.mNumberChannels))
            let frameCount = totalFloats / channels
            guard frameCount > 0 else { return }

            let samples = data.assumingMemoryBound(to: Float.self)
            if channels == 1 {
                appendMonoSamples(samples, count: frameCount)
            } else {
                let invChannels = 1.0 / Float(channels)
                for frame in 0 ..< frameCount {
                    var sum: Float = 0
                    let base = frame * channels
                    for ch in 0 ..< channels {
                        sum += samples[base + ch]
                    }
                    let mixed = sum * invChannels
                    ringBuffer[ringWriteIndex] = mixed
                    ringWriteIndex = (ringWriteIndex + 1) & (fftSize - 1)
                }
                samplesSinceLastFFT += frameCount
            }
        }

        let now = CFAbsoluteTimeGetCurrent()
        let effectiveDispatchInterval = isLowPowerMode ? lowPowerMinDispatchInterval : minDispatchInterval
        if samplesSinceLastFFT >= 384, (now - lastDispatchTime) >= effectiveDispatchInterval {
            samplesSinceLastFFT = 0
            lastDispatchTime = now
            computeAndBroadcastSpectrum()
        }
    }

    private func appendMonoSamples(_ samples: UnsafePointer<Float>, count: Int) {
        let mask = fftSize - 1
        for i in 0 ..< count {
            ringBuffer[ringWriteIndex] = samples[i]
            ringWriteIndex = (ringWriteIndex + 1) & mask
        }
        samplesSinceLastFFT += count
    }

    private func computeAndBroadcastSpectrum() {
        guard let fftSetup else { return }

        // Linearize circular ring buffer into fftInput
        let firstPart = fftSize - ringWriteIndex
        ringBuffer.withUnsafeBufferPointer { ringPtr in
            fftInput.withUnsafeMutableBufferPointer { dstPtr in
                guard let src = ringPtr.baseAddress, let dst = dstPtr.baseAddress else { return }
                memcpy(dst, src.advanced(by: ringWriteIndex), firstPart * MemoryLayout<Float>.size)
                if ringWriteIndex > 0 {
                    memcpy(dst.advanced(by: firstPart), src, ringWriteIndex * MemoryLayout<Float>.size)
                }
            }
        }

        // Apply Hann window
        vDSP_vmul(fftInput, 1, hannWindow, 1, &fftInput, 1, vDSP_Length(fftSize))

        // Execute real-to-complex FFT
        let halfSize = fftSize / 2
        splitReal.withUnsafeMutableBufferPointer { realBuf in
            splitImag.withUnsafeMutableBufferPointer { imagBuf in
                var splitComplex = DSPSplitComplex(
                    realp: realBuf.baseAddress!,
                    imagp: imagBuf.baseAddress!
                )

                fftInput.withUnsafeBytes { rawBytes in
                    let complexPtr = rawBytes.bindMemory(to: DSPComplex.self)
                    vDSP_ctoz(complexPtr.baseAddress!, 2, &splitComplex, 1, vDSP_Length(halfSize))
                }

                vDSP_fft_zrip(fftSetup, &splitComplex, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&splitComplex, 1, &magnitudes, 1, vDSP_Length(halfSize))
            }
        }

        // Normalize power spectrum: vDSP_fft_zrip scales by 2x, so divide squared mags by N^2
        let normFactor = 1.0 / Float(fftSize * fftSize)
        let binWidth = Float(sampleRate) / Float(fftSize)

        var bandDBs = [Float](repeating: -96.0, count: Self.bandCount)
        var framePeakDB: Float = -96.0

        for i in 0 ..< Self.bandCount {
            let range = bandRanges[i]
            let startBin = max(1, Int(round(range.low / binWidth)))
            let endBin = min(halfSize - 1, max(startBin, Int(round(range.high / binWidth)) - 1))

            var powerSum: Float = 0
            var binPeak: Float = 0
            for bin in startBin ... endBin {
                let p = magnitudes[bin]
                powerSum += p
                if p > binPeak { binPeak = p }
            }
            let binCount = Float(endBin - startBin + 1)
            // Blend RMS (70%) + local peak (30%) so sharp vocal/snare harmonics stand out crisply
            let energy = ((powerSum / binCount) * 0.70 + binPeak * 0.30) * normFactor
            let rms = sqrt(max(energy, 0)) * bandGains[i]
            let db = 20.0 * log10(max(rms, 1e-6))
            bandDBs[i] = db
            if db > framePeakDB { framePeakDB = db }
        }

        // Adaptive global + per-band rolling peak AGC so every bar uses its full 0..1 vertical range
        // instead of flattening into a uniform wall on loudness-maximized tracks.
        if framePeakDB > -65.0 {
            if framePeakDB > rollingPeakDB {
                rollingPeakDB += (framePeakDB - rollingPeakDB) * 0.28
            } else {
                rollingPeakDB += (framePeakDB - rollingPeakDB) * 0.012
            }
            rollingPeakDB = min(-4.0, max(-36.0, rollingPeakDB))
        }

        // Silence gate: stay strictly at 0 during Apple Music buffering, silent intros, or muted output
        let isSilentFrame = framePeakDB < -62.0

        var rawLinear = [Float](repeating: 0, count: Self.bandCount)
        var rawSum: Float = 0

        for i in 0 ..< Self.bandCount {
            let db = bandDBs[i]
            if db > -62.0 {
                if db > bandRollingPeakDB[i] {
                    bandRollingPeakDB[i] += (db - bandRollingPeakDB[i]) * 0.25
                } else {
                    bandRollingPeakDB[i] += (db - bandRollingPeakDB[i]) * 0.014
                }
                bandRollingPeakDB[i] = min(-4.0, max(-40.0, bandRollingPeakDB[i]))
            }

            if isSilentFrame {
                rawLinear[i] = 0
                previousLinear[i] = 0
            } else {
                // Blend per-band peak (55%) + global peak (45%) with a tight 17 dB dynamic window
                let refPeak = bandRollingPeakDB[i] * 0.55 + rollingPeakDB * 0.45
                let maxDB = refPeak + 0.8
                let minDB = maxDB - 17.5
                let norm = max(0, min(1, (db - minDB) / (maxDB - minDB)))
                rawLinear[i] = norm
                rawSum += norm
            }
        }

        let meanLinear = rawSum / Float(Self.bandCount)
        var visualBands = [Double](repeating: 0, count: Self.bandCount)

        for visualIdx in 0 ..< Self.bandCount {
            let bandIdx = visualBandOrder[visualIdx]
            let linear = rawLinear[bandIdx]

            // Positive spectral-flux punch on beats & vocal/snare attacks
            let flux = max(0, linear - previousLinear[bandIdx])
            previousLinear[bandIdx] = linear

            // Inter-band contrast expansion: widen separation between adjacent bars
            let contrasted = max(0, min(1, linear + (linear - meanLinear) * 0.55))
            let shaped = isSilentFrame ? 0 : min(1.0, powf(contrasted, 1.55) + flux * 0.65)

            // Crisp attack, nimble release (no heavy double smoothing)
            let current = smoothedBands[visualIdx]
            let coeff: Float = shaped > current ? 0.92 : 0.36
            let rawNext = current + (shaped - current) * coeff
            let next: Float = (isSilentFrame && rawNext < 0.003) ? 0 : rawNext
            smoothedBands[visualIdx] = next
            visualBands[visualIdx] = Double(next)
        }

        let activeHandlers = snapshotHandlers()
        guard !activeHandlers.isEmpty else { return }

        DispatchQueue.main.async {
            for handler in activeHandlers {
                handler(visualBands)
            }
        }
    }
}

// MARK: - SwiftUI Native 6-Bar Apple-Style Spectrum Controller

@MainActor
private final class SpectrumController: ObservableObject {
    static let barCount = 6

    private enum SpectrumMode {
        /// Real-time audio tap is starting or active; never synthesize fake motion during silence/buffering.
        case live
        /// Synthetic motion only when real-time spectrogram is disabled, tap creation failed, or Settings demo preview has no audio.
        case simulated
    }

    private let consumerID = UUID()
    private var cancellables = Set<AnyCancellable>()
    private var isPlaying = false
    private var isVisible = false
    private var allowSimulatedPreview = false
    private var mode: SpectrumMode = .live

    /// Target levels [0...1] fed by live FFT (or nil when in organic simulated mode)
    private var liveTargets: [Double] = Array(repeating: 0, count: 6)
    /// Current rendered levels [0...1] interpolated at display refresh rate
    private(set) var displayLevels: [Double] = Array(repeating: 0, count: 6)
    private var lastFrameDate: Date?

    /// True while playing or while bars are smoothly settling down to paused dots.
    @Published private(set) var needsAnimationFrames = false
    @Published private(set) var isLowPowerMode: Bool = BoringViewCoordinator.shared.isLowPowerMode
    @Published private(set) var isDisplayAsleep: Bool = BoringViewCoordinator.shared.isDisplayAsleep

    // Uncorrelated frequencies & phases so every bar jumps independently (0.10...1.0) in fallback mode
    private static let simFreqA: [Double] = [6.4, 8.9, 5.3, 9.7, 7.2, 6.1]
    private static let simFreqB: [Double] = [11.3, 14.1, 10.6, 15.2, 12.7, 13.4]
    private static let simPhase: [Double] = [0.3, 2.4, 4.9, 1.1, 3.7, 5.6]

    init() {
        Defaults.publisher(.realAudioSpectrogram)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.reconfigureTap()
            }
            .store(in: &cancellables)

        BoringViewCoordinator.shared.$isLowPowerMode
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                self?.isLowPowerMode = enabled
            }
            .store(in: &cancellables)

        BoringViewCoordinator.shared.$isDisplayAsleep
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] asleep in
                guard let self else { return }
                self.isDisplayAsleep = asleep
                self.reconfigureTap()
                if asleep {
                    if self.needsAnimationFrames { self.needsAnimationFrames = false }
                    self.lastFrameDate = nil
                    if #available(macOS 14.2, *) {
                        SystemAudioSpectrumAnalyzer.shared.stopImmediatelyIfIdle()
                    }
                } else if self.isPlaying && self.isVisible {
                    if !self.needsAnimationFrames { self.needsAnimationFrames = true }
                }
            }
            .store(in: &cancellables)
    }

    deinit {
        cancellables.forEach { $0.cancel() }
        cancellables.removeAll()
        if #available(macOS 14.2, *) {
            SystemAudioSpectrumAnalyzer.shared.removeConsumer(id: consumerID)
        }
    }

    func update(isPlaying: Bool, isVisible: Bool, allowSimulatedPreview: Bool = false) {
        let changed = (self.isPlaying != isPlaying)
            || (self.isVisible != isVisible)
            || (self.allowSimulatedPreview != allowSimulatedPreview)
        self.isPlaying = isPlaying
        self.isVisible = isVisible
        self.allowSimulatedPreview = allowSimulatedPreview
        if changed {
            reconfigureTap()
            if isPlaying && isVisible && !isDisplayAsleep {
                if !needsAnimationFrames { needsAnimationFrames = true }
            } else if !isVisible || isDisplayAsleep {
                if needsAnimationFrames { needsAnimationFrames = false }
                lastFrameDate = nil
            } else {
                // Keep animating briefly so bars glide smoothly back into calm dots on pause
                if !needsAnimationFrames && displayLevels.contains(where: { $0 > 0.005 }) {
                    needsAnimationFrames = true
                }
            }
        }
    }

    private func reconfigureTap() {
        guard isPlaying && isVisible && !isDisplayAsleep else {
            mode = .live
            liveTargets = Array(repeating: 0, count: Self.barCount)
            if #available(macOS 14.2, *) {
                SystemAudioSpectrumAnalyzer.shared.removeConsumer(id: consumerID)
            }
            return
        }

        if allowSimulatedPreview {
            mode = .simulated
            if #available(macOS 14.2, *) {
                SystemAudioSpectrumAnalyzer.shared.removeConsumer(id: consumerID)
            }
            return
        }

        if Defaults[.realAudioSpectrogram], #available(macOS 14.2, *) {
            // Stay strictly in `.live` (0.0 targets) while the tap initializes and while audio is silent/buffering.
            mode = .live
            liveTargets = Array(repeating: 0, count: Self.barCount)
            SystemAudioSpectrumAnalyzer.shared.addConsumer(id: consumerID) { [weak self] levels in
                Task { @MainActor [weak self] in
                    guard let self, self.isPlaying, self.isVisible, !self.allowSimulatedPreview else { return }
                    if let levels, levels.count == Self.barCount {
                        self.mode = .live
                        self.liveTargets = levels
                    } else {
                        // Only reached if CoreAudio tap creation/start returned an OSStatus error
                        self.mode = .simulated
                    }
                }
            }
        } else {
            mode = .simulated
            if #available(macOS 14.2, *) {
                SystemAudioSpectrumAnalyzer.shared.removeConsumer(id: consumerID)
            }
        }
    }

    /// Advances smooth display-rate interpolation and returns the 6 normalized bar heights [0...1].
    func stepLevels(at date: Date, reduceMotion: Bool) -> [Double] {
        let rawDt = lastFrameDate.map { date.timeIntervalSince($0) } ?? (1.0 / 60.0)
        lastFrameDate = date
        let maxStep = isLowPowerMode ? 0.1 : 0.05
        let dt = min(max(rawDt, 1.0 / 120.0), maxStep)

        if reduceMotion {
            let staticLevels: [Double]
            if !isPlaying {
                staticLevels = Array(repeating: 0.0, count: Self.barCount)
            } else if mode == .live {
                staticLevels = liveTargets.contains(where: { $0 > 0.02 })
                    ? [0.42, 0.68, 0.85, 0.55, 0.78, 0.48]
                    : Array(repeating: 0.0, count: Self.barCount)
            } else {
                staticLevels = [0.42, 0.68, 0.85, 0.55, 0.78, 0.48]
            }
            displayLevels = staticLevels
            return staticLevels
        }

        let t = date.timeIntervalSinceReferenceDate
        var maxEnergy = 0.0

        for i in 0 ..< Self.barCount {
            let target: Double
            if !isPlaying {
                target = 0.0
            } else if mode == .live {
                target = liveTargets[i]
            } else {
                // High-contrast independent multi-harmonic motion when live audio tap is off/unavailable
                let w1 = sin(t * Self.simFreqA[i] + Self.simPhase[i]) * 0.5 + 0.5
                let w2 = sin(t * Self.simFreqB[i] + Self.simPhase[i] * 1.9) * 0.5 + 0.5
                let spike = pow(sin(t * (3.7 + Double(i) * 0.73) + Self.simPhase[i]) * 0.5 + 0.5, 3.0)
                let combined = pow(w1 * 0.45 + w2 * 0.25 + spike * 0.30, 1.35)
                target = min(1.0, 0.08 + combined * 0.92)
            }

            let current = displayLevels[i]
            // Ultra-snappy attack (~10ms tau), crisp elastic falloff (~48ms tau)
            let tau = target > current ? 0.010 : 0.048
            let alpha = 1.0 - exp(-dt / tau)
            let next = current + (target - current) * alpha
            let snapped = ((target == 0.0) && next < 0.004) ? 0.0 : next
            displayLevels[i] = snapped
            if snapped > maxEnergy { maxEnergy = snapped }
        }

        if !isPlaying && maxEnergy == 0 && needsAnimationFrames {
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.isPlaying else { return }
                self.needsAnimationFrames = false
                self.lastFrameDate = nil
            }
        }

        return displayLevels
    }
}

// MARK: - SwiftUI Canvas View (Zero NSViewRepresentable, Zero .mask Flash)

struct AudioSpectrumView: View {
    @Binding var isPlaying: Bool
    var color: Color = .white
    var allowSimulatedPreview: Bool = false

    @StateObject private var controller = SpectrumController()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isPaused = !controller.needsAnimationFrames || reduceMotion || controller.isDisplayAsleep
        let interval: Double? = controller.isLowPowerMode ? (1.0 / 20.0) : nil
        TimelineView(.animation(minimumInterval: interval, paused: isPaused)) { timeline in
            let levels = controller.stepLevels(at: timeline.date, reduceMotion: reduceMotion)

            Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                let count = SpectrumController.barCount
                guard count > 0, size.width > 1, size.height > 1 else { return }

                // Minimalist, ultra-slim 6 capsules with full vertical dynamic range
                let barWidth = max(1.35, min(1.55, size.width / (CGFloat(count) * 2.05)))
                let spacing = max(1.3, (size.width - CGFloat(count) * barWidth) / CGFloat(max(1, count - 1)))
                let totalContentWidth = CGFloat(count) * barWidth + CGFloat(max(0, count - 1)) * spacing
                let originX = (size.width - totalContentWidth) * 0.5

                let minHeight = barWidth // Perfectly circular dot at rest / silence
                let maxHeight = max(minHeight, size.height)

                let topColor = color.opacity(0.98)
                let bottomColor = color.opacity(0.76)

                for i in 0 ..< count {
                    let level = max(0.0, min(1.0, levels[i]))
                    let barHeight = minHeight + CGFloat(level) * (maxHeight - minHeight)
                    let x = originX + CGFloat(i) * (barWidth + spacing)
                    let y = (size.height - barHeight) * 0.5

                    let rect = CGRect(x: x, y: y, width: barWidth, height: barHeight)
                    let capsule = Path(roundedRect: rect, cornerRadius: barWidth * 0.5)
                    context.fill(
                        capsule,
                        with: .linearGradient(
                            Gradient(colors: [topColor, bottomColor]),
                            startPoint: CGPoint(x: rect.midX, y: rect.minY),
                            endPoint: CGPoint(x: rect.midX, y: rect.maxY)
                        )
                    )
                }
            }
        }
        .onAppear {
            controller.update(isPlaying: isPlaying, isVisible: true, allowSimulatedPreview: allowSimulatedPreview)
        }
        .onDisappear {
            controller.update(isPlaying: isPlaying, isVisible: false, allowSimulatedPreview: allowSimulatedPreview)
        }
        .onChange(of: isPlaying) { _, newValue in
            controller.update(isPlaying: newValue, isVisible: true, allowSimulatedPreview: allowSimulatedPreview)
        }
        .onChange(of: allowSimulatedPreview) { _, newValue in
            controller.update(isPlaying: isPlaying, isVisible: true, allowSimulatedPreview: newValue)
        }
    }
}

#Preview {
    AudioSpectrumView(isPlaying: .constant(true), color: .cyan)
        .frame(width: 22, height: 14)
        .padding()
        .background(.black)
}
