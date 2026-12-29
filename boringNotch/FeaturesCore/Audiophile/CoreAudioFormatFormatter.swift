//
//  CoreAudioFormatFormatter.swift
//  boringNotch
//
//  Pure Foundation types and strictly factual CoreAudio hardware chain formatter.
//  Compiled into both `boringNotch` and `boringNotchTests` via `FeaturesCore`.
//

import Foundation

/// Transport interface reported by CoreAudio for the active default output device.
public enum AudioTransportKind: String, Equatable, Hashable, Sendable, CaseIterable {
    case bluetooth
    case usb
    case builtIn
    case hdmi
    case airPlay
    case thunderbolt
    case virtual
    case other

    /// Maps a raw CoreAudio `kAudioDevicePropertyTransportType` FourCC value to `AudioTransportKind`.
    /// Constants match macOS `CoreAudio/AudioHardwareBase.h`.
    public static func fromCoreAudioTransportType(_ rawValue: UInt32) -> AudioTransportKind {
        switch rawValue {
        case 0x626C7565, // 'blue' kAudioDeviceTransportTypeBluetooth
             0x626C6561: // 'blea' kAudioDeviceTransportTypeBluetoothLE
            return .bluetooth
        case 0x75736220: // 'usb ' kAudioDeviceTransportTypeUSB
            return .usb
        case 0x626C746E: // 'bltn' kAudioDeviceTransportTypeBuiltIn
            return .builtIn
        case 0x68646D69, // 'hdmi' kAudioDeviceTransportTypeHDMI
             0x64707274: // 'dprt' kAudioDeviceTransportTypeDisplayPort
            return .hdmi
        case 0x61697270: // 'airp' kAudioDeviceTransportTypeAirPlay
            return .airPlay
        case 0x7468756E: // 'thun' kAudioDeviceTransportTypeThunderbolt
            return .thunderbolt
        case 0x76697274, // 'virt' kAudioDeviceTransportTypeVirtual
             0x67727570: // 'grup' kAudioDeviceTransportTypeAggregate
            return .virtual
        default:
            return .other
        }
    }

    /// Returns an Apple SF Symbol matching GravityNotch's audio routing iconography.
    public func sfSymbolName(deviceName: String = "") -> String {
        let lower = deviceName.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpod") { return "airpods" }
        if lower.contains("beats") || lower.contains("headphone") || lower.contains("casque") {
            return "headphones"
        }

        switch self {
        case .builtIn:
            return "laptopcomputer"
        case .bluetooth:
            return "headphones"
        case .usb:
            return "cable.connector"
        case .hdmi:
            return "tv"
        case .airPlay:
            return "airplayaudio"
        case .thunderbolt:
            return "bolt.horizontal.fill"
        case .virtual:
            return "waveform"
        case .other:
            return "hifispeaker.fill"
        }
    }
}

/// Factual snapshot of the active macOS CoreAudio output hardware chain.
public struct AudioChainSnapshot: Equatable, Hashable, Sendable {
    public let deviceName: String
    public let sampleRateHz: Double
    public let bitDepth: Int?
    public let channelCount: Int
    public let transportKind: AudioTransportKind

    public init(
        deviceName: String,
        sampleRateHz: Double,
        bitDepth: Int? = nil,
        channelCount: Int = 2,
        transportKind: AudioTransportKind = .other
    ) {
        self.deviceName = deviceName
        self.sampleRateHz = sampleRateHz
        self.bitDepth = bitDepth
        self.channelCount = max(0, channelCount)
        self.transportKind = transportKind
    }

    /// True when CoreAudio reported a finite, positive hardware sample rate.
    public var hasValidSampleRate: Bool {
        sampleRateHz.isFinite && sampleRateHz > 0
    }
}

/// Output verbosity for formatted CoreAudio chain labels.
public enum AudioChainBadgeFormatStyle: Equatable, Hashable, Sendable {
    /// Device name + sample rate + optional bit depth (e.g. `USB DAC · 96 kHz · 24-bit`).
    case full
    /// Sample rate + optional bit depth only for tight surfaces (e.g. `96 kHz · 24-bit`).
    case compact
}

/// Formats genuine CoreAudio hardware attributes into crisp, strictly factual strings.
///
/// Never invents marketing or codec claims ("Lossless", "Hi-Res", "Dolby Atmos", "Spatial").
public enum CoreAudioFormatFormatter {
    public static let separator = " · "
    public static let defaultMaxDeviceNameLength = 22
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    /// Formats a hardware sample rate in Hz:
    /// - `44100` -> `44.1 kHz`
    /// - `48000` -> `48 kHz`
    /// - `88200` -> `88.2 kHz`
    /// - `96000` -> `96 kHz`
    /// - `192000` -> `192 kHz`
    public static func formatSampleRate(_ sampleRateHz: Double) -> String? {
        guard sampleRateHz.isFinite, sampleRateHz > 0 else { return nil }

        if sampleRateHz >= 1000.0 {
            let khz = sampleRateHz / 1000.0
            let tenths = Int((khz * 10.0).rounded())
            guard tenths > 0 else { return nil }
            if tenths % 10 == 0 {
                return "\(tenths / 10) kHz"
            }
            let value = Double(tenths) / 10.0
            return String(format: "%.1f kHz", locale: posixLocale, value)
        }

        let hz = Int(sampleRateHz.rounded())
        guard hz > 0 else { return nil }
        return "\(hz) Hz"
    }

    /// Formats a genuine integer PCM hardware bit depth (e.g. `24` -> `24-bit`).
    public static func formatBitDepth(_ bitDepth: Int?) -> String? {
        guard let bitDepth, bitDepth > 0, bitDepth <= 64 else { return nil }
        return "\(bitDepth)-bit"
    }

    /// Normalizes whitespace and cleanly truncates overly long device names without trailing spaces.
    public static func sanitizeDeviceName(
        _ rawName: String,
        maxLength: Int = defaultMaxDeviceNameLength
    ) -> String? {
        guard maxLength > 0 else { return nil }
        let collapsed = rawName
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        guard !collapsed.isEmpty else { return nil }
        guard collapsed.count > maxLength else { return collapsed }

        if maxLength == 1 {
            return "…"
        }

        let prefixLimit = maxLength - 1
        var truncated = String(collapsed.prefix(prefixLimit))
        while truncated.last?.isWhitespace == true {
            truncated.removeLast()
        }
        guard !truncated.isEmpty else {
            return String(collapsed.prefix(prefixLimit)) + "…"
        }
        return truncated + "…"
    }

    /// Produces a factual hardware chain string for the requested surface style.
    public static func format(
        _ snapshot: AudioChainSnapshot,
        style: AudioChainBadgeFormatStyle = .full,
        maxDeviceNameLength: Int = defaultMaxDeviceNameLength
    ) -> String {
        var segments: [String] = []

        if style == .full,
           let cleanName = sanitizeDeviceName(snapshot.deviceName, maxLength: maxDeviceNameLength) {
            segments.append(cleanName)
        }

        if let rate = formatSampleRate(snapshot.sampleRateHz) {
            segments.append(rate)
        }

        if let depth = formatBitDepth(snapshot.bitDepth) {
            segments.append(depth)
        }

        return segments.joined(separator: separator)
    }

    /// Produces a spoken factual summary for VoiceOver / tooltip accessibility.
    public static func accessibilitySummary(for snapshot: AudioChainSnapshot) -> String {
        var parts: [String] = []
        if let name = sanitizeDeviceName(snapshot.deviceName, maxLength: 64) {
            parts.append(name)
        }
        if let rate = formatSampleRate(snapshot.sampleRateHz) {
            parts.append(rate)
        }
        if let depth = formatBitDepth(snapshot.bitDepth) {
            parts.append(depth)
        }
        if snapshot.channelCount > 0 {
            parts.append("\(snapshot.channelCount) ch")
        }
        return parts.joined(separator: ", ")
    }
}
