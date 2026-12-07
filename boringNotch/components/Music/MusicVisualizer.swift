//
//  MusicVisualizer.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 02/08/24.
//
import Accelerate
import AppKit
import Cocoa
import Combine
import CoreAudio
import Defaults
import SwiftUI

// MARK: - Real-Time System Audio FFT Analyzer (macOS 14.2+)

@available(macOS 14.2, *)
private final class SystemAudioSpectrumAnalyzer: @unchecked Sendable {
    static let shared = SystemAudioSpectrumAnalyzer()

    /// Leaf lock protecting ONLY `consumers`. Never hold across CoreAudio HAL calls or queue syncs.
    private let consumersLock = NSLock()
    private var consumers: [UUID: ([CGFloat]?) -> Void] = [:]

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

    // 4 Apple-style bands: [Bass, Low-Mid, High-Mid, Treble]
    private var smoothedBands: [Float] = [0, 0, 0, 0]
    private var hasReceivedNonZeroAudio = false
    private var silentCallbacksBeforeFirstSignal = 0
    private var lastDispatchTime: CFAbsoluteTime = 0
    private let minDispatchInterval: CFAbsoluteTime = 1.0 / 35.0

    // Frequency bands (Hz): leftmost = bass -> rightmost = treble
    private let bandRanges: [(low: Float, high: Float)] = [
        (35, 200),      // Bar 0: Bass / Kick / Sub
        (200, 750),     // Bar 1: Low-Mids / Warmth / Snare body
        (750, 2_800),   // Bar 2: High-Mids / Vocals / Presence
        (2_800, 12_000) // Bar 3: Treble / Hi-Hats / Air
    ]

    // Pink-noise tilt compensation so treble responds naturally alongside bass
    private let bandGains: [Float] = [0.85, 1.50, 2.50, 4.20]

    private init() {
        hannWindow = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&hannWindow, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))

        ringBuffer = [Float](repeating: 0, count: fftSize)
        fftInput = [Float](repeating: 0, count: fftSize)
        splitReal = [Float](repeating: 0, count: fftSize / 2)
        splitImag = [Float](repeating: 0, count: fftSize / 2)
        magnitudes = [Float](repeating: 0, count: fftSize / 2)
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
    }

    deinit {
        pendingStopWorkItem?.cancel()
        stopCaptureOnControlQueue()
        if let setup = fftSetup {
            vDSP_destroy_fftsetup(setup)
        }
    }

    private func setConsumer(id: UUID, handler: @escaping ([CGFloat]?) -> Void) {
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

    private func snapshotHandlers() -> [([CGFloat]?) -> Void] {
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
    func addConsumer(id: UUID, handler: @escaping ([CGFloat]?) -> Void) {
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

    private func scheduleStopIfIdleOnControlQueue() {
        pendingStopWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingStopWorkItem = nil
            guard !self.hasAnyConsumers() else { return }
            self.stopCaptureOnControlQueue()
            // Allow retrying cleanly if the user toggles the setting off and back on
            self.isUnavailable = false
        }
        pendingStopWorkItem = workItem
        // Debounce teardown by 1.0s so closed <-> open notch transitions keep the tap seamless
        controlQueue.asyncAfter(deadline: .now() + 1.0, execute: workItem)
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
            smoothedBands = [0, 0, 0, 0]
            hasReceivedNonZeroAudio = false
            silentCallbacksBeforeFirstSignal = 0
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
                    if !hasReceivedNonZeroAudio && abs(mixed) > 1e-6 {
                        hasReceivedNonZeroAudio = true
                    }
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
                    if !hasReceivedNonZeroAudio && abs(mixed) > 1e-6 {
                        hasReceivedNonZeroAudio = true
                    }
                    ringBuffer[ringWriteIndex] = mixed
                    ringWriteIndex = (ringWriteIndex + 1) & (fftSize - 1)
                }
                samplesSinceLastFFT += frameCount
            }
        }

        let now = CFAbsoluteTimeGetCurrent()
        if samplesSinceLastFFT >= 512, (now - lastDispatchTime) >= minDispatchInterval {
            samplesSinceLastFFT = 0
            lastDispatchTime = now
            computeAndBroadcastSpectrum()
        }
    }

    private func appendMonoSamples(_ samples: UnsafePointer<Float>, count: Int) {
        let mask = fftSize - 1
        var sawSignal = hasReceivedNonZeroAudio
        for i in 0 ..< count {
            let s = samples[i]
            if !sawSignal && abs(s) > 1e-6 {
                sawSignal = true
            }
            ringBuffer[ringWriteIndex] = s
            ringWriteIndex = (ringWriteIndex + 1) & mask
        }
        hasReceivedNonZeroAudio = sawSignal
        samplesSinceLastFFT += count
    }

    private func computeAndBroadcastSpectrum() {
        guard let fftSetup else { return }

        if !hasReceivedNonZeroAudio {
            silentCallbacksBeforeFirstSignal += 1
            // After ~2.5s of strictly 0.0 buffers without ever seeing a single non-zero float
            // (typical when System Audio Recording permission was denied), signal fallback mode.
            if silentCallbacksBeforeFirstSignal >= 85 {
                notifyFallbackToAllConsumers()
                return
            }
        }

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

        // Normalize power spectrum: vDSP_fft_zrip scales by 2x, so divide squared mags by (2 * N)^2
        let normFactor = 1.0 / Float(fftSize * fftSize)
        let binWidth = Float(sampleRate) / Float(fftSize)

        var outputBands = [CGFloat](repeating: 0, count: 4)

        for i in 0 ..< 4 {
            let range = bandRanges[i]
            let startBin = max(1, Int(round(range.low / binWidth)))
            let endBin = min(halfSize - 1, max(startBin, Int(round(range.high / binWidth)) - 1))

            var powerSum: Float = 0
            for bin in startBin ... endBin {
                powerSum += magnitudes[bin]
            }
            let binCount = Float(endBin - startBin + 1)
            let rms = sqrt((powerSum / binCount) * normFactor) * bandGains[i]

            // Perceptual dB scaling: quiet stays low, louder intensity grows taller
            let db = 20.0 * log10(max(rms, 1e-6))
            let minDB: Float = -58.0
            let maxDB: Float = -10.0
            let linear = max(0, min(1, (db - minDB) / (maxDB - minDB)))
            let target = powf(linear, 1.20)

            // Fast attack on beats/transients, smooth fluid release
            let current = smoothedBands[i]
            let coeff: Float = target > current ? 0.58 : 0.24
            let next = current + (target - current) * coeff
            smoothedBands[i] = next
            outputBands[i] = CGFloat(next)
        }

        let activeHandlers = snapshotHandlers()
        guard !activeHandlers.isEmpty else { return }

        DispatchQueue.main.async {
            for handler in activeHandlers {
                handler(outputBands)
            }
        }
    }
}

// MARK: - AudioSpectrum NSView

class AudioSpectrum: NSView {
    private var barLayers: [CAShapeLayer] = []
    private var barScales: [CGFloat] = []
    private var isPlaying: Bool = false
    private var isActive: Bool = false
    private var fallbackTimer: Timer?
    private var settingCancellable: AnyCancellable?
    private let consumerID = UUID()

    private let minPlayingScale: CGFloat = 0.20
    private let pausedScale: CGFloat = 0.35

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupBars()
        observeSettings()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        setupBars()
        observeSettings()
    }

    private func observeSettings() {
        settingCancellable = Defaults.publisher(.realAudioSpectrogram)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isActive else { return }
                self.reconfigureAnimationMode()
            }
    }

    private func setupBars() {
        let barWidth: CGFloat = 2
        let barCount = 4
        let spacing: CGFloat = barWidth
        let totalWidth = CGFloat(barCount) * (barWidth + spacing)
        let totalHeight: CGFloat = 14
        frame.size = CGSize(width: totalWidth, height: totalHeight)

        for i in 0 ..< barCount {
            let xPosition = CGFloat(i) * (barWidth + spacing)
            let barLayer = CAShapeLayer()
            barLayer.frame = CGRect(x: xPosition, y: 0, width: barWidth, height: totalHeight)
            barLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            barLayer.position = CGPoint(x: xPosition + barWidth / 2, y: totalHeight / 2)
            barLayer.fillColor = NSColor.white.cgColor
            barLayer.backgroundColor = NSColor.white.cgColor
            barLayer.allowsGroupOpacity = false
            barLayer.masksToBounds = true
            let path = NSBezierPath(
                roundedRect: CGRect(x: 0, y: 0, width: barWidth, height: totalHeight),
                xRadius: barWidth / 2,
                yRadius: barWidth / 2
            )
            barLayer.path = path.cgPath
            barLayer.transform = CATransform3DMakeScale(1, pausedScale, 1)
            barLayers.append(barLayer)
            barScales.append(pausedScale)
            layer?.addSublayer(barLayer)
        }
    }

    deinit {
        settingCancellable?.cancel()
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        if #available(macOS 14.2, *) {
            SystemAudioSpectrumAnalyzer.shared.removeConsumer(id: consumerID)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopAnimating()
        } else if isPlaying {
            startAnimating()
        }
    }

    private func startAnimating() {
        guard !isActive, window != nil else { return }
        isActive = true
        reconfigureAnimationMode()
    }

    private func reconfigureAnimationMode() {
        guard isActive else { return }

        if Defaults[.realAudioSpectrogram], #available(macOS 14.2, *) {
            stopFallbackAnimation()
            SystemAudioSpectrumAnalyzer.shared.addConsumer(id: consumerID) { [weak self] levels in
                guard let self, self.isActive else { return }
                if let levels {
                    self.stopFallbackAnimation()
                    self.applyLiveLevels(levels)
                } else {
                    // Tap unavailable or permission denied (all-zero stream): keep bars alive
                    self.startFallbackAnimation()
                }
            }
            return
        } else if #available(macOS 14.2, *) {
            SystemAudioSpectrumAnalyzer.shared.removeConsumer(id: consumerID)
        }

        // Simulated mode (when setting is off or macOS < 14.2)
        startFallbackAnimation()
    }

    private func stopAnimating() {
        guard isActive else { return }
        isActive = false

        stopFallbackAnimation()

        if #available(macOS 14.2, *) {
            SystemAudioSpectrumAnalyzer.shared.removeConsumer(id: consumerID)
        }

        resetBars()
    }

    private func applyLiveLevels(_ levels: [CGFloat]) {
        guard isActive, levels.count == barLayers.count else { return }

        barLayers.forEach { $0.removeAnimation(forKey: "scaleY") }

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.065)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))

        for (i, barLayer) in barLayers.enumerated() {
            let normalized = max(0, min(1, levels[i]))
            let targetScale = minPlayingScale + normalized * (1.0 - minPlayingScale)
            barScales[i] = targetScale
            barLayer.transform = CATransform3DMakeScale(1, targetScale, 1)
        }

        CATransaction.commit()
    }

    private func startFallbackAnimation() {
        guard fallbackTimer == nil else { return }
        updateFallbackBars()
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.updateFallbackBars()
        }
    }

    private func stopFallbackAnimation() {
        guard fallbackTimer != nil else { return }
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        barLayers.forEach { $0.removeAnimation(forKey: "scaleY") }
    }

    private func updateFallbackBars() {
        for (i, barLayer) in barLayers.enumerated() {
            let currentScale = barScales[i]
            let targetScale = CGFloat.random(in: 0.35 ... 1.0)
            barScales[i] = targetScale
            let animation = CABasicAnimation(keyPath: "transform.scale.y")
            animation.fromValue = currentScale
            animation.toValue = targetScale
            animation.duration = 0.3
            animation.autoreverses = true
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
            if #available(macOS 13.0, *) {
                animation.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 24, preferred: 24)
            }
            barLayer.add(animation, forKey: "scaleY")
        }
    }

    private func resetBars() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.18)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))

        for (i, barLayer) in barLayers.enumerated() {
            barLayer.removeAllAnimations()
            barLayer.transform = CATransform3DMakeScale(1, pausedScale, 1)
            barScales[i] = pausedScale
        }

        CATransaction.commit()
    }

    func setPlaying(_ playing: Bool) {
        guard playing != isPlaying || (playing && !isActive && window != nil) else { return }
        isPlaying = playing
        if isPlaying {
            startAnimating()
        } else {
            stopAnimating()
        }
    }
}

struct AudioSpectrumView: NSViewRepresentable {
    @Binding var isPlaying: Bool

    func makeNSView(context: Context) -> AudioSpectrum {
        let spectrum = AudioSpectrum()
        spectrum.setPlaying(isPlaying)
        return spectrum
    }

    func updateNSView(_ nsView: AudioSpectrum, context: Context) {
        nsView.setPlaying(isPlaying)
    }

    static func dismantleNSView(_ nsView: AudioSpectrum, coordinator: ()) {
        nsView.setPlaying(false)
    }
}

#Preview {
    AudioSpectrumView(isPlaying: .constant(true))
        .frame(width: 16, height: 20)
        .padding()
}
