//
//  CoreAudioChainMonitor.swift
//  boringNotch
//
//  100% event-driven CoreAudio hardware output chain monitor.
//  - Dedicated serial DispatchQueue for all HAL queries & property listeners
//  - Zero polling timers, zero macOS privacy permissions, 0% idle CPU when unused/asleep/disabled
//  - Clean listener teardown on default output switch, stream reconfiguration, and deinit
//

import Combine
import CoreAudio
import Defaults
import Foundation

@MainActor
public final class CoreAudioChainMonitor: ObservableObject {
    public static let shared = CoreAudioChainMonitor()

    /// Latest factual CoreAudio hardware chain snapshot for the system default output device.
    @Published public private(set) var snapshot: AudioChainSnapshot?

    /// True while HAL property listeners are actively registered.
    @Published public private(set) var isMonitoring: Bool = false

    private let halDriver: CoreAudioHALDriver
    private var activeObserverTokens: Set<UUID> = []
    private var isExplicitlyStarted: Bool = false
    private var cancellables: Set<AnyCancellable> = []

    public init() {
        self.halDriver = CoreAudioHALDriver()

        self.halDriver.setSnapshotHandler { [weak self] newSnapshot in
            Task { @MainActor [weak self] in
                guard let self, self.isMonitoring else { return }
                if self.snapshot != newSnapshot {
                    self.snapshot = newSnapshot
                }
            }
        }

        // Suspend/resume cleanly when the user toggles the badge setting or display sleeps/wakes.
        Defaults.publisher(.showAudioChainBadge, options: [])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.reconcileMonitoringState()
                }
            }
            .store(in: &cancellables)

        BoringViewCoordinator.shared.$isDisplayAsleep
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.reconcileMonitoringState()
                }
            }
            .store(in: &cancellables)
    }

    deinit {
        cancellables.removeAll()
        halDriver.stop()
    }

    /// Explicitly starts monitoring (useful when a coordinator wants live snapshots independent of view tokens).
    public func start() {
        isExplicitlyStarted = true
        reconcileMonitoringState()
    }

    /// Stops explicit monitoring (HAL listeners tear down once no view observer tokens remain).
    public func stop() {
        isExplicitlyStarted = false
        reconcileMonitoringState()
    }

    /// Registers an active UI consumer so HAL listeners run only while at least one badge is visible.
    @discardableResult
    public func beginObserving() -> UUID {
        let token = UUID()
        activeObserverTokens.insert(token)
        reconcileMonitoringState()
        return token
    }

    /// Unregisters a previously acquired UI consumer token; tears down HAL listeners when count reaches zero.
    public func endObserving(_ token: UUID) {
        activeObserverTokens.remove(token)
        reconcileMonitoringState()
    }

    /// Requests an immediate off-main re-read of the current hardware chain if monitoring is active.
    public func refreshNow() {
        guard isMonitoring else { return }
        halDriver.refreshNow()
    }

    private var shouldMonitor: Bool {
        Defaults[.showAudioChainBadge]
            && !BoringViewCoordinator.shared.isDisplayAsleep
            && (isExplicitlyStarted || !activeObserverTokens.isEmpty)
    }

    private func reconcileMonitoringState() {
        let desired = shouldMonitor
        guard desired != isMonitoring else { return }
        isMonitoring = desired
        if desired {
            halDriver.start()
        } else {
            halDriver.stop()
        }
    }
}

// MARK: - Dedicated Serial-Queue CoreAudio HAL Driver

/// Owns all CoreAudio property listener blocks and device/stream IDs exclusively on a single serial queue.
/// Keeping HAL state strictly queue-confined eliminates lock-ordering hazards and MainActor stalls.
private final class CoreAudioHALDriver: @unchecked Sendable {
    private let queue = DispatchQueue(
        label: "theboringteam.boringnotch.audiophile.coreaudio",
        qos: .utility
    )
    private var onSnapshot: (@Sendable (AudioChainSnapshot?) -> Void)?

    private var isRunning: Bool = false
    private var observedDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var attachedDeviceProperties: [(AudioObjectPropertySelector, AudioObjectPropertyScope)] = []
    private var observedStreamIDs: [AudioObjectID] = []
    private var systemListener: AudioObjectPropertyListenerBlock?
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var streamListener: AudioObjectPropertyListenerBlock?
    private var pendingRefresh: DispatchWorkItem?
    private var hasPublishedSnapshot: Bool = false
    private var lastPublishedSnapshot: AudioChainSnapshot?

    private static let coalesceInterval: TimeInterval = 0.035

    private static let deviceWatchedProperties: [(AudioObjectPropertySelector, AudioObjectPropertyScope)] = [
        (kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal),
        (kAudioDevicePropertyStreamConfiguration, kAudioDevicePropertyScopeOutput),
        (kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput),
        (kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal),
        (kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal)
    ]

    init() {}

    func setSnapshotHandler(_ handler: @escaping @Sendable (AudioChainSnapshot?) -> Void) {
        queue.async { [weak self] in
            self?.onSnapshot = handler
        }
    }

    func start() {
        queue.async { [weak self] in
            self?.startOnQueue()
        }
    }

    func stop() {
        // Strong capture of `self` guarantees teardown executes to completion even when called from monitor `deinit`.
        queue.async {
            self.stopOnQueue()
        }
    }

    func refreshNow() {
        queue.async { [weak self] in
            guard let self, self.isRunning else { return }
            self.pendingRefresh?.cancel()
            self.pendingRefresh = nil
            self.publishCurrentSnapshotOnQueue(force: true)
        }
    }

    // MARK: - Queue-Confined Lifecycle

    private func startOnQueue() {
        guard !isRunning else { return }
        isRunning = true
        hasPublishedSnapshot = false
        lastPublishedSnapshot = nil

        attachSystemListenerOnQueue()
        rebindDeviceAndStreamsOnQueue()
        publishCurrentSnapshotOnQueue(force: true)
    }

    private func stopOnQueue() {
        pendingRefresh?.cancel()
        pendingRefresh = nil

        guard isRunning || systemListener != nil || deviceListener != nil || streamListener != nil else {
            return
        }

        isRunning = false
        removeStreamListenersOnQueue()
        removeDeviceListenersOnQueue()
        removeSystemListenerOnQueue()
        hasPublishedSnapshot = false
        lastPublishedSnapshot = nil
    }

    private func scheduleCoalescedRefreshOnQueue() {
        guard isRunning else { return }
        pendingRefresh?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.isRunning else { return }
            self.pendingRefresh = nil
            self.publishCurrentSnapshotOnQueue(force: false)
        }
        pendingRefresh = item
        queue.asyncAfter(deadline: .now() + Self.coalesceInterval, execute: item)
    }

    // MARK: - System Default Output Listener

    private func attachSystemListenerOnQueue() {
        guard systemListener == nil else { return }
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isRunning else { return }
            self.rebindDeviceAndStreamsOnQueue()
            self.scheduleCoalescedRefreshOnQueue()
        }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            queue,
            listener
        )
        if status == noErr {
            systemListener = listener
        }
    }

    private func removeSystemListenerOnQueue() {
        guard let listener = systemListener else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            queue,
            listener
        )
        systemListener = nil
    }

    // MARK: - Device & Output Stream Listeners

    private func rebindDeviceAndStreamsOnQueue() {
        removeStreamListenersOnQueue()
        removeDeviceListenersOnQueue()

        let defaultDevice = queryDefaultOutputDeviceID()
        guard defaultDevice != AudioObjectID(kAudioObjectUnknown) else { return }

        observedDeviceID = defaultDevice

        let listener: AudioObjectPropertyListenerBlock = { [weak self] numberAddresses, addresses in
            guard let self, self.isRunning else { return }
            let buffer = UnsafeBufferPointer(start: addresses, count: Int(numberAddresses))
            let streamsChanged = buffer.contains {
                $0.mSelector == kAudioDevicePropertyStreams
                    || $0.mSelector == kAudioDevicePropertyStreamConfiguration
            }
            if streamsChanged {
                self.rebindStreamsOnQueue(for: self.observedDeviceID)
            }
            self.scheduleCoalescedRefreshOnQueue()
        }
        deviceListener = listener

        var attached: [(AudioObjectPropertySelector, AudioObjectPropertyScope)] = []
        for (selector, scope) in Self.deviceWatchedProperties {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: scope,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectHasProperty(defaultDevice, &address) else { continue }
            if AudioObjectAddPropertyListenerBlock(defaultDevice, &address, queue, listener) == noErr {
                attached.append((selector, scope))
            }
        }
        attachedDeviceProperties = attached

        rebindStreamsOnQueue(for: defaultDevice)
    }

    private func removeDeviceListenersOnQueue() {
        guard observedDeviceID != AudioObjectID(kAudioObjectUnknown),
              let listener = deviceListener else {
            observedDeviceID = AudioObjectID(kAudioObjectUnknown)
            attachedDeviceProperties.removeAll()
            deviceListener = nil
            return
        }

        for (selector, scope) in attachedDeviceProperties {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: scope,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(observedDeviceID, &address, queue, listener)
        }

        observedDeviceID = AudioObjectID(kAudioObjectUnknown)
        attachedDeviceProperties.removeAll()
        deviceListener = nil
    }

    private func rebindStreamsOnQueue(for deviceID: AudioObjectID) {
        removeStreamListenersOnQueue()
        guard deviceID != AudioObjectID(kAudioObjectUnknown) else { return }

        let streamIDs = queryOutputStreamIDs(for: deviceID)
        guard !streamIDs.isEmpty else { return }

        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isRunning else { return }
            self.scheduleCoalescedRefreshOnQueue()
        }
        streamListener = listener

        var attached: [AudioObjectID] = []
        for streamID in streamIDs {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioStreamPropertyPhysicalFormat,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectHasProperty(streamID, &address) else { continue }
            if AudioObjectAddPropertyListenerBlock(streamID, &address, queue, listener) == noErr {
                attached.append(streamID)
            }
        }
        observedStreamIDs = attached
    }

    private func removeStreamListenersOnQueue() {
        guard let listener = streamListener else {
            observedStreamIDs.removeAll()
            return
        }
        for streamID in observedStreamIDs {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioStreamPropertyPhysicalFormat,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(streamID, &address, queue, listener)
        }
        observedStreamIDs.removeAll()
        streamListener = nil
    }

    // MARK: - CoreAudio Hardware Queries (Queue-Confined)

    private func publishCurrentSnapshotOnQueue(force: Bool) {
        let next = readCurrentSnapshotOnQueue()
        guard force || !hasPublishedSnapshot || next != lastPublishedSnapshot else { return }
        hasPublishedSnapshot = true
        lastPublishedSnapshot = next
        onSnapshot?(next)
    }

    private func readCurrentSnapshotOnQueue() -> AudioChainSnapshot? {
        let deviceID = observedDeviceID != AudioObjectID(kAudioObjectUnknown)
            ? observedDeviceID
            : queryDefaultOutputDeviceID()
        guard deviceID != AudioObjectID(kAudioObjectUnknown) else { return nil }

        let deviceName = queryDeviceName(for: deviceID) ?? ""
        let transportKind = queryTransportKind(for: deviceID)
        let channelCount = queryOutputChannelCount(for: deviceID)
        var sampleRateHz = queryNominalSampleRate(for: deviceID) ?? 0

        let streamIDs = observedStreamIDs.isEmpty ? queryOutputStreamIDs(for: deviceID) : observedStreamIDs
        let physicalFormat = queryPrimaryPhysicalFormat(for: streamIDs)

        if sampleRateHz <= 0, let physicalRate = physicalFormat?.mSampleRate, physicalRate.isFinite, physicalRate > 0 {
            sampleRateHz = physicalRate
        }

        let bitDepth = extractFactualBitDepth(from: physicalFormat, transportKind: transportKind)

        guard sampleRateHz.isFinite && sampleRateHz > 0 else { return nil }

        return AudioChainSnapshot(
            deviceName: deviceName,
            sampleRateHz: sampleRateHz,
            bitDepth: bitDepth,
            channelCount: channelCount,
            transportKind: transportKind
        )
    }

    private func queryDefaultOutputDeviceID() -> AudioObjectID {
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var dataSize = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceID
        )
        return status == noErr ? deviceID : AudioObjectID(kAudioObjectUnknown)
    }

    private func queryDeviceName(for deviceID: AudioObjectID) -> String? {
        var cfNameRef: Unmanaged<CFString>?
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, &cfNameRef)
        guard status == noErr, let retained = cfNameRef?.takeRetainedValue() else { return nil }
        return retained as String
    }

    private func queryTransportKind(for deviceID: AudioObjectID) -> AudioTransportKind {
        var transportType: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return .other }
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, &transportType)
        guard status == noErr else { return .other }

        switch transportType {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return .bluetooth
        case kAudioDeviceTransportTypeUSB:
            return .usb
        case kAudioDeviceTransportTypeBuiltIn:
            return .builtIn
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            return .hdmi
        case kAudioDeviceTransportTypeAirPlay:
            return .airPlay
        case kAudioDeviceTransportTypeThunderbolt:
            return .thunderbolt
        case kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate:
            return .virtual
        default:
            return .other
        }
    }

    private func queryNominalSampleRate(for deviceID: AudioObjectID) -> Double? {
        for scope in [kAudioObjectPropertyScopeGlobal, kAudioDevicePropertyScopeOutput] {
            var rate: Float64 = 0
            var dataSize = UInt32(MemoryLayout<Float64>.size)
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyNominalSampleRate,
                mScope: scope,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectHasProperty(deviceID, &address) else { continue }
            let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, &rate)
            if status == noErr, rate.isFinite, rate > 0 {
                return rate
            }
        }
        return nil
    }

    private func queryOutputChannelCount(for deviceID: AudioObjectID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return 0 }

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize) == noErr,
              dataSize >= UInt32(MemoryLayout<AudioBufferList>.size) else {
            return 0
        }

        let rawBuffer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawBuffer.deallocate() }

        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, rawBuffer)
        guard status == noErr else { return 0 }

        let listPointer = rawBuffer.bindMemory(to: AudioBufferList.self, capacity: 1)
        let buffers = UnsafeMutableAudioBufferListPointer(listPointer)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private func queryOutputStreamIDs(for deviceID: AudioObjectID) -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return [] }

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioStreamID>.size
        guard count > 0 else { return [] }

        var streamIDs = [AudioStreamID](repeating: 0, count: count)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, &streamIDs)
        guard status == noErr else { return [] }

        let actualCount = min(count, Int(dataSize) / MemoryLayout<AudioStreamID>.size)
        return Array(streamIDs.prefix(actualCount)).filter { $0 != AudioObjectID(kAudioObjectUnknown) }
    }

    private func queryPrimaryPhysicalFormat(for streamIDs: [AudioObjectID]) -> AudioStreamBasicDescription? {
        for streamID in streamIDs {
            var format = AudioStreamBasicDescription()
            var dataSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioStreamPropertyPhysicalFormat,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectHasProperty(streamID, &address) else { continue }
            let status = AudioObjectGetPropertyData(streamID, &address, 0, nil, &dataSize, &format)
            if status == noErr, format.mFormatID != 0 {
                return format
            }
        }
        return nil
    }

    /// Reports genuine hardware PCM bit depth only when CoreAudio exposes an integer PCM physical stream
    /// on a wired/direct output. Wireless codecs (Bluetooth/AirPlay), virtual buses, and float32 DSP
    /// mix endpoints return `nil` rather than fabricating a misleading bit depth.
    private func extractFactualBitDepth(
        from physicalFormat: AudioStreamBasicDescription?,
        transportKind: AudioTransportKind
    ) -> Int? {
        switch transportKind {
        case .bluetooth, .airPlay, .virtual:
            return nil
        case .usb, .builtIn, .hdmi, .thunderbolt, .other:
            break
        }

        guard let format = physicalFormat,
              format.mFormatID == kAudioFormatLinearPCM else {
            return nil
        }

        let isFloat = (format.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        guard !isFloat else { return nil }

        let bits = Int(format.mBitsPerChannel)
        guard bits > 0, bits <= 64 else { return nil }
        return bits
    }
}
