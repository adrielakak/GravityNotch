//
//  NotchCustomizationModels.swift
//  boringNotch
//
//  Customization models, presets, and shared surface/border renderers used identically
//  by both the real notch (ContentView) and the interactive Notch Live Studio in Settings.
//

import AppKit
import Defaults
import SwiftUI

// MARK: - Surface & Border Styles

enum NotchBorderStyle: String, CaseIterable, Identifiable, Codable, Defaults.Serializable {
    case none
    case subtleGlass
    case accent
    case dynamicAlbum

    var id: String { rawValue }

    var localizedTitle: LocalizedStringKey {
        switch self {
        case .none: return "None"
        case .subtleGlass: return "Subtle Glass"
        case .accent: return "Accent"
        case .dynamicAlbum: return "Album Art"
        }
    }
}

enum NotchSurfaceStyle: String, CaseIterable, Identifiable, Codable, Defaults.Serializable {
    case pureBlack
    case tintedOpen
    case customColor

    var id: String { rawValue }

    var localizedTitle: LocalizedStringKey {
        switch self {
        case .pureBlack: return "Pure OLED"
        case .tintedOpen: return "Tinted Glow"
        case .customColor: return "Custom Color"
        }
    }
}

// MARK: - Reorderable Header Items & Tabs

enum NotchTabItem: String, CaseIterable, Identifiable, Codable, Defaults.Serializable {
    case home
    case shelf
    case clipboard
    case agents

    var id: String { rawValue }

    static let defaultOrder: [NotchTabItem] = [.home, .shelf, .clipboard, .agents]

    var label: String {
        switch self {
        case .home: return "Home"
        case .shelf: return "Shelf"
        case .clipboard: return "Clips"
        case .agents: return "Agents"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .shelf: return "tray.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .agents: return "sparkles"
        }
    }

    var notchView: NotchViews {
        switch self {
        case .home: return .home
        case .shelf: return .shelf
        case .clipboard: return .clipboard
        case .agents: return .agents
        }
    }

    var canBeHidden: Bool {
        self != .home
    }

    var isEnabled: Bool {
        get {
            switch self {
            case .home: return true
            case .shelf: return Defaults[.boringShelf]
            case .clipboard: return Defaults[.showClipboardTab]
            case .agents: return Defaults[.showAgentsTab]
            }
        }
        nonmutating set {
            switch self {
            case .home: break
            case .shelf: Defaults[.boringShelf] = newValue
            case .clipboard: Defaults[.showClipboardTab] = newValue
            case .agents: Defaults[.showAgentsTab] = newValue
            }
        }
    }

    static func normalizedOrder(_ stored: [NotchTabItem]) -> [NotchTabItem] {
        var result: [NotchTabItem] = []
        for item in stored where !result.contains(item) {
            result.append(item)
        }
        for item in defaultOrder where !result.contains(item) {
            result.append(item)
        }
        return result
    }
}

enum NotchHeaderTool: String, CaseIterable, Identifiable, Codable, Defaults.Serializable {
    case camera
    case ocr
    case caffeine
    case timer
    case settings
    case battery

    var id: String { rawValue }

    static let defaultOrder: [NotchHeaderTool] = [.camera, .ocr, .caffeine, .timer, .settings, .battery]

    var localizedTitle: LocalizedStringKey {
        switch self {
        case .camera: return "Camera"
        case .ocr: return "OCR Capture"
        case .caffeine: return "Caffeine"
        case .timer: return "Timer"
        case .settings: return "Settings"
        case .battery: return "Battery"
        }
    }

    var icon: String {
        switch self {
        case .camera: return "web.camera"
        case .ocr: return "text.viewfinder"
        case .caffeine: return "cup.and.saucer"
        case .timer: return "timer"
        case .settings: return "gear"
        case .battery: return "battery.75percent"
        }
    }

    var isEnabled: Bool {
        get {
            switch self {
            case .camera: return Defaults[.showMirror]
            case .ocr: return Defaults[.showOCRButton]
            case .caffeine: return Defaults[.showCaffeineButton]
            case .timer: return Defaults[.showTimerButton]
            case .settings: return Defaults[.settingsIconInNotch]
            case .battery: return Defaults[.showBatteryIndicator]
            }
        }
        nonmutating set {
            switch self {
            case .camera: Defaults[.showMirror] = newValue
            case .ocr: Defaults[.showOCRButton] = newValue
            case .caffeine:
                Defaults[.showCaffeineButton] = newValue
                if !newValue {
                    Task { @MainActor in CaffeineManager.shared.deactivate() }
                }
            case .timer:
                Defaults[.showTimerButton] = newValue
                if !newValue {
                    Task { @MainActor in NotchTimerManager.shared.cancel() }
                }
            case .settings: Defaults[.settingsIconInNotch] = newValue
            case .battery: Defaults[.showBatteryIndicator] = newValue
            }
        }
    }

    static func normalizedOrder(_ stored: [NotchHeaderTool]) -> [NotchHeaderTool] {
        var result: [NotchHeaderTool] = []
        for item in stored where !result.contains(item) {
            result.append(item)
        }
        for item in defaultOrder where !result.contains(item) {
            result.append(item)
        }
        return result
    }
}

// MARK: - 1-Click Style Presets

enum NotchStylePreset: String, CaseIterable, Identifiable {
    case oledPure
    case liquidRim
    case accentGlow
    case musicSync

    var id: String { rawValue }

    var localizedTitle: LocalizedStringKey {
        switch self {
        case .oledPure: return "Pure OLED"
        case .liquidRim: return "Liquid Rim"
        case .accentGlow: return "Accent Glow"
        case .musicSync: return "Music Sync"
        }
    }

    var localizedSubtitle: LocalizedStringKey {
        switch self {
        case .oledPure: return "Seamless pure black"
        case .liquidRim: return "Subtle glass outline"
        case .accentGlow: return "Tinted glow & rim"
        case .musicSync: return "Matches album art"
        }
    }

    func matchesCurrentDefaults() -> Bool {
        let surface = Defaults[.notchSurfaceStyle]
        let border = Defaults[.notchBorderStyle]
        switch self {
        case .oledPure:
            return surface == .pureBlack && border == .none
        case .liquidRim:
            return surface == .pureBlack && border == .subtleGlass
        case .accentGlow:
            return surface == .tintedOpen && border == .accent
        case .musicSync:
            return surface == .tintedOpen && border == .dynamicAlbum
        }
    }

    @MainActor
    func apply() {
        switch self {
        case .oledPure:
            Defaults[.notchSurfaceStyle] = .pureBlack
            Defaults[.notchBorderStyle] = .none
        case .liquidRim:
            Defaults[.notchSurfaceStyle] = .pureBlack
            Defaults[.notchBorderStyle] = .subtleGlass
        case .accentGlow:
            Defaults[.notchSurfaceStyle] = .tintedOpen
            Defaults[.notchBorderStyle] = .accent
            Defaults[.notchCustomColorData] = nil
            Defaults[.notchTintIntensity] = 0.28
        case .musicSync:
            Defaults[.notchSurfaceStyle] = .tintedOpen
            Defaults[.notchBorderStyle] = .dynamicAlbum
            Defaults[.notchTintIntensity] = 0.34
            Defaults[.coloredSpectrogram] = true
            Defaults[.playerColorTinting] = true
            Defaults[.lightingEffect] = true
        }
    }
}

// MARK: - Color Encoding Helpers & Shared Live Surface Renderer

enum NotchColorCodec {
    static let fallbackTint = Color(red: 0.145, green: 0.388, blue: 0.922)

    static func decode(_ data: Data?, fallback: Color = fallbackTint) -> Color {
        guard let data,
              let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) else {
            return fallback
        }
        return Color(nsColor: nsColor)
    }

    static func encode(_ color: Color) -> Data? {
        let nsColor = NSColor(color)
        return try? NSKeyedArchiver.archivedData(withRootObject: nsColor, requiringSecureCoding: false)
    }
}

/// Shared notch background used identically in `ContentView` and `NotchLiveStudioView`.
struct NotchSurfaceBackground: View {
    let surfaceStyle: NotchSurfaceStyle
    let borderStyle: NotchBorderStyle
    let customColorData: Data?
    let tintIntensity: Double
    let albumColor: Color
    let isOpen: Bool

    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    private var baseTintColor: Color {
        if borderStyle == .dynamicAlbum && surfaceStyle == .tintedOpen {
            return albumColor
        }
        if let data = customColorData {
            return NotchColorCodec.decode(data)
        }
        return reactiveAccent
    }

    var body: some View {
        let clamped = max(0.08, min(0.85, tintIntensity))
        switch surfaceStyle {
        case .pureBlack:
            Color.black
        case .tintedOpen:
            ZStack {
                Color.black
                if isOpen {
                    // Top strip stays pure black to blend seamlessly with the hardware camera notch
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black.opacity(0.85), location: 0.20),
                            .init(color: baseTintColor.opacity(clamped * 0.42), location: 0.65),
                            .init(color: baseTintColor.opacity(clamped * 0.62), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        case .customColor:
            let fill = NotchColorCodec.decode(customColorData)
            ZStack {
                Color.black
                fill.opacity(max(0.28, min(0.95, clamped + 0.25)))
                LinearGradient(
                    colors: [Color.black.opacity(0.28), Color.clear, Color.black.opacity(0.18)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }
}

/// Shared notch border overlay used identically in `ContentView` and `NotchLiveStudioView`.
struct NotchBorderOverlay: View {
    let shape: NotchShape
    let borderStyle: NotchBorderStyle
    let albumColor: Color
    let isOpen: Bool

    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    private var strokeColor: Color? {
        switch borderStyle {
        case .none:
            return nil
        case .subtleGlass:
            return Color.white.opacity(isOpen ? 0.16 : 0.13)
        case .accent:
            return reactiveAccent.opacity(isOpen ? 0.68 : 0.55)
        case .dynamicAlbum:
            return albumColor.opacity(isOpen ? 0.65 : 0.52)
        }
    }

    var body: some View {
        if let strokeColor {
            shape
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.clear,
                            strokeColor.opacity(0.55),
                            strokeColor
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: borderStyle == .subtleGlass ? 0.9 : 1.15
                )
                .allowsHitTesting(false)
        }
    }
}
