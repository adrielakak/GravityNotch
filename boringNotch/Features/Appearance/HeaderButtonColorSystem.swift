//
//  HeaderButtonColorSystem.swift
//  boringNotch
//
//  Per-button and global color customization for notch header tools
//  (Classic, Monochrome, Accent, or Custom color per button).
//

import Defaults
import SwiftUI

enum NotchButtonColorMode: String, CaseIterable, Identifiable, Codable, Defaults.Serializable {
    case classic
    case monochrome
    case accent
    case custom

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .classic:
            return String(localized: "Classic")
        case .monochrome:
            return String(localized: "Monochrome")
        case .accent:
            return String(localized: "Accent")
        case .custom:
            return String(localized: "Custom")
        }
    }
}

extension Defaults.Keys {
    /// Controls how notch header buttons (Caffeine, Timer, OCR, Camera, Settings) are colored.
    static let headerButtonColorMode = Key<NotchButtonColorMode>("headerButtonColorMode", default: .classic)
    /// Per-tool custom icon colors encoded with `NotchColorCodec`, keyed by `NotchHeaderTool.rawValue`.
    static let headerToolCustomColors = Key<[String: Data]>("headerToolCustomColors", default: [:])
}

enum NotchButtonColorResolver {
    static let customizableTools: [NotchHeaderTool] = [.camera, .ocr, .caffeine, .timer, .settings]

    static func defaultColor(for tool: NotchHeaderTool, isActive: Bool) -> Color {
        guard isActive else { return .white }
        switch tool {
        case .caffeine:
            return CaffeinePickerView.accent
        case .timer:
            return NotchTimerManager.accent
        default:
            return .white
        }
    }

    static func color(
        for tool: NotchHeaderTool,
        isActive: Bool,
        mode: NotchButtonColorMode,
        customColors: [String: Data],
        accentColor: Color
    ) -> Color {
        switch mode {
        case .classic:
            return defaultColor(for: tool, isActive: isActive)
        case .monochrome:
            return isActive ? .white : .white.opacity(0.82)
        case .accent:
            return isActive ? accentColor : .white
        case .custom:
            if let data = customColors[tool.rawValue] {
                let decoded = NotchColorCodec.decode(data, fallback: .white)
                return isActive ? decoded : decoded.opacity(tool == .caffeine || tool == .timer ? 0.72 : 1.0)
            }
            return defaultColor(for: tool, isActive: isActive)
        }
    }

    static func resolvedAccentColor(useCustomAccent: Bool, customAccentData: Data?) -> Color {
        if useCustomAccent, let data = customAccentData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }
}

struct HeaderButtonColorSettingsSection: View {
    @Default(.headerButtonColorMode) private var colorMode
    @Default(.headerToolCustomColors) private var customColors
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData

    private var activeAccent: Color {
        NotchButtonColorResolver.resolvedAccentColor(
            useCustomAccent: useCustomAccentColor,
            customAccentData: customAccentColorData
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Header buttons", selection: $colorMode) {
                ForEach(NotchButtonColorMode.allCases) { mode in
                    Text(mode.localizedTitle).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if colorMode == .monochrome {
                Text("All header icons stay clean monochrome white, even when Caffeine or Timer is active.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if colorMode == .custom {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Pick a custom color for each header button")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if !customColors.isEmpty {
                            Button("Reset colors") {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    customColors = [:]
                                }
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                        }
                    }

                    ForEach(NotchButtonColorResolver.customizableTools) { tool in
                        HStack(spacing: 10) {
                            Image(systemName: tool.icon)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(
                                    NotchButtonColorResolver.color(
                                        for: tool,
                                        isActive: true,
                                        mode: .custom,
                                        customColors: customColors,
                                        accentColor: activeAccent
                                    )
                                )
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.black.opacity(0.85))
                                )

                            Text(tool.localizedTitle)
                                .font(.subheadline)

                            Spacer()

                            if customColors[tool.rawValue] != nil {
                                Button {
                                    customColors.removeValue(forKey: tool.rawValue)
                                } label: {
                                    Image(systemName: "arrow.counterclockwise")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(String(localized: "Reset button color"))
                            }

                            ColorPicker(
                                "",
                                selection: Binding(
                                    get: {
                                        if let data = customColors[tool.rawValue] {
                                            return NotchColorCodec.decode(data, fallback: .white)
                                        }
                                        return NotchButtonColorResolver.defaultColor(for: tool, isActive: true)
                                    },
                                    set: { newColor in
                                        customColors[tool.rawValue] = NotchColorCodec.encode(newColor)
                                    }
                                ),
                                supportsOpacity: false
                            )
                            .labelsHidden()
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 2)
    }
}
