//
//  SettingsView.swift
//  boringNotch
//
//  Redesigned interactive "Notch Studio" Settings:
//  5 clear tabs (Studio, Media, Modules, General, Advanced) with a live WYSIWYG notch preview
//  and zero regressions across all existing GravityNotch preferences.
//

import AVFoundation
import Defaults
import EventKit
import KeyboardShortcuts
import LaunchAtLogin
import Sparkle
import SwiftUI
import SwiftUIIntrospect

// MARK: - Root Settings Window View

struct SettingsView: View {
    @State private var selectedTab: String = "Studio"
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData

    let updaterController: SPUStandardUpdaterController?

    init(updaterController: SPUStandardUpdaterController? = nil) {
        self.updaterController = updaterController
    }

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    private var resolvedUpdaterController: SPUStandardUpdaterController {
        if let updaterController {
            return updaterController
        }
        return SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedTab) {
                NavigationLink(value: "Studio") {
                    Label("Studio", systemImage: "sparkles")
                }
                NavigationLink(value: "Media") {
                    Label("Media", systemImage: "music.note")
                }
                NavigationLink(value: "Modules") {
                    Label("Modules", systemImage: "square.grid.2x2")
                }
                NavigationLink(value: "General") {
                    Label("General", systemImage: "slider.horizontal.3")
                }
                NavigationLink(value: "Advanced") {
                    Label("Advanced", systemImage: "gearshape.2")
                }
            }
            .listStyle(SidebarListStyle())
            .tint(reactiveAccent)
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 168, ideal: 182, max: 210)
        } detail: {
            Group {
                switch selectedTab {
                case "Studio":
                    StudioSettingsView()
                case "Media":
                    Media()
                case "Modules":
                    ModulesSettingsView()
                case "General":
                    GeneralSettings()
                case "Advanced":
                    Advanced(updaterController: resolvedUpdaterController)
                default:
                    StudioSettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .sidebarToggle)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("")
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
            ToolbarItem(placement: .automatic) {
                Button("Quit app") {
                    NSApp.terminate(nil)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 740, minHeight: 560)
        .background(Color(NSColor.windowBackgroundColor))
        .tint(reactiveAccent)
    }
}

// MARK: - 1. Studio & Appearance (Default Tab)

struct StudioSettingsView: View {
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var musicManager = MusicManager.shared

    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData
    @Default(.notchSurfaceStyle) private var notchSurfaceStyle
    @Default(.notchBorderStyle) private var notchBorderStyle
    @Default(.notchCustomColorData) private var notchCustomColorData
    @Default(.notchTintIntensity) private var notchTintIntensity

    // Advanced visual & sizing defaults
    @Default(.enableShadow) private var enableShadow
    @Default(.cornerRadiusScaling) private var cornerRadiusScaling
    @Default(.showNotHumanFace) private var showNotHumanFace
    @Default(.notchHeightMode) private var notchHeightMode
    @Default(.notchHeight) private var notchHeight
    @Default(.nonNotchHeightMode) private var nonNotchHeightMode
    @Default(.nonNotchHeight) private var nonNotchHeight

    @State private var studioMode: NotchStudioMode = .open
    @State private var showVisualAdvanced: Bool = false
    @State private var customAccentColor: Color = .accentColor
    @State private var selectedPresetColor: PresetAccentColor? = nil
    @State private var notchSurfaceColor: Color = NotchColorCodec.fallbackTint

    private let curatedSurfaceSwatches: [(name: String, color: Color)] = [
        ("Ocean", Color(red: 0.145, green: 0.388, blue: 0.922)),
        ("Indigo", Color(red: 0.388, green: 0.251, blue: 0.890)),
        ("Emerald", Color(red: 0.094, green: 0.635, blue: 0.451)),
        ("Crimson", Color(red: 0.863, green: 0.200, blue: 0.314)),
        ("Amber", Color(red: 0.890, green: 0.490, blue: 0.090)),
        ("Slate", Color(red: 0.282, green: 0.318, blue: 0.380))
    ]

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    private var albumAccent: Color {
        if musicManager.albumArt !== defaultImage {
            return Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.65)
        }
        return Color(red: 0.34, green: 0.58, blue: 1.0)
    }

    var body: some View {
        Form {
            // Interactive Live Notch Studio
            Section {
                NotchLiveStudioView(mode: $studioMode, allowEditing: true, showModePicker: true)
                    .padding(.vertical, 2)
            }

            // 1-Click Visual Themes
            Section {
                HStack(spacing: 10) {
                    ForEach(NotchStylePreset.allCases) { preset in
                        StylePresetCard(
                            preset: preset,
                            isSelected: matchesPreset(preset),
                            accentColor: reactiveAccent,
                            albumColor: albumAccent
                        ) {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                                preset.apply()
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Quick Themes")
            }

            // Colors & Surface Customization
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    // Accent color selector
                    HStack {
                        Text("Accent color")
                        Spacer()
                        Picker("", selection: $useCustomAccentColor) {
                            Text("System").tag(false)
                            Text("Custom").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                    }

                    if useCustomAccentColor {
                        HStack(spacing: 10) {
                            ForEach(PresetAccentColor.allCases) { preset in
                                AccentCircleButton(
                                    isSelected: selectedPresetColor == preset,
                                    color: preset.color
                                ) {
                                    selectedPresetColor = preset
                                    customAccentColor = preset.color
                                    saveAccentColor(preset.color)
                                }
                            }

                            Spacer()

                            ColorPicker(selection: Binding(
                                get: { customAccentColor },
                                set: { newColor in
                                    customAccentColor = newColor
                                    selectedPresetColor = nil
                                    saveAccentColor(newColor)
                                }
                            ), supportsOpacity: false) {
                                Text("Pick a Color")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.vertical, 2)

                // Notch border style
                Picker("Notch border", selection: $notchBorderStyle) {
                    ForEach(NotchBorderStyle.allCases) { style in
                        Text(style.localizedTitle).tag(style)
                    }
                }
                .pickerStyle(.segmented)

                // Notch surface style
                Picker("Notch surface", selection: $notchSurfaceStyle) {
                    ForEach(NotchSurfaceStyle.allCases) { style in
                        Text(style.localizedTitle).tag(style)
                    }
                }
                .pickerStyle(.segmented)

                // Custom notch tint color & intensity when not Pure OLED
                if notchSurfaceStyle != .pureBlack {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Text("Notch color")
                            Spacer()
                            if notchSurfaceStyle == .tintedOpen && notchCustomColorData != nil {
                                Button("Match accent") {
                                    withAnimation(.easeOut(duration: 0.2)) {
                                        notchCustomColorData = nil
                                    }
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }
                        }

                        HStack(spacing: 9) {
                            ForEach(curatedSurfaceSwatches, id: \.name) { swatch in
                                AccentCircleButton(
                                    isSelected: notchCustomColorData != nil && colorsAreEqual(notchSurfaceColor, swatch.color),
                                    color: swatch.color
                                ) {
                                    notchSurfaceColor = swatch.color
                                    notchCustomColorData = NotchColorCodec.encode(swatch.color)
                                }
                            }

                            Spacer()

                            ColorPicker(selection: Binding(
                                get: { notchSurfaceColor },
                                set: { newColor in
                                    notchSurfaceColor = newColor
                                    notchCustomColorData = NotchColorCodec.encode(newColor)
                                }
                            ), supportsOpacity: false) {
                                Text("Custom")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Slider(value: $notchTintIntensity, in: 0.10...0.85, step: 0.02) {
                            HStack {
                                Text("Tint intensity")
                                Spacer()
                                Text("\(Int(notchTintIntensity * 100))%")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Colors & Surface")
            } footer: {
                Text("Pure OLED blends seamlessly with the MacBook camera notch. Tinted Glow keeps the camera area pure black and subtly tints the expanded notch.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Collapsible Visual & Sizing Options
            Section {
                ClickableDisclosureGroup("Visual & Layout Options", isExpanded: $showVisualAdvanced) {
                    Defaults.Toggle(key: .enableShadow) {
                        Text("Enable window shadow")
                    }
                    Defaults.Toggle(key: .cornerRadiusScaling) {
                        Text("Corner radius scaling")
                    }
                    Toggle("Always show tabs", isOn: $coordinator.alwaysShowTabs)
                    Toggle("Remember last tab", isOn: $coordinator.openLastTabByDefault)
                    Defaults.Toggle(key: .showNotHumanFace) {
                        Text("Show cool face animation while inactive")
                    }

                    Divider()
                        .padding(.vertical, 4)

                    Picker(selection: $notchHeightMode, label: Text("Notch height on notch displays")) {
                        Text("Match real notch height").tag(WindowHeightMode.matchRealNotchSize)
                        Text("Match menu bar height").tag(WindowHeightMode.matchMenuBar)
                        Text("Custom height").tag(WindowHeightMode.custom)
                    }
                    .onChange(of: notchHeightMode) {
                        switch notchHeightMode {
                        case .matchRealNotchSize: notchHeight = 38
                        case .matchMenuBar: notchHeight = 44
                        case .custom: notchHeight = 38
                        }
                        NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                    }

                    if notchHeightMode == .custom {
                        Slider(value: $notchHeight, in: 15...45, step: 1) {
                            Text("Custom notch size - \(notchHeight, specifier: "%.0f")")
                        }
                        .onChange(of: notchHeight) {
                            NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                        }
                    }

                    Picker("Notch height on non-notch displays", selection: $nonNotchHeightMode) {
                        Text("Match menubar height").tag(WindowHeightMode.matchMenuBar)
                        Text("Match real notch height").tag(WindowHeightMode.matchRealNotchSize)
                        Text("Custom height").tag(WindowHeightMode.custom)
                    }
                    .onChange(of: nonNotchHeightMode) {
                        switch nonNotchHeightMode {
                        case .matchMenuBar: nonNotchHeight = 24
                        case .matchRealNotchSize: nonNotchHeight = 32
                        case .custom: nonNotchHeight = 32
                        }
                        NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                    }

                    if nonNotchHeightMode == .custom {
                        Slider(value: $nonNotchHeight, in: 0...40, step: 1) {
                            Text("Custom notch size - \(nonNotchHeight, specifier: "%.0f")")
                        }
                        .onChange(of: nonNotchHeight) {
                            NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                        }
                    }
                }
            }
        }
        .navigationTitle("Studio")
        .onAppear {
            loadAccentColor()
            notchSurfaceColor = NotchColorCodec.decode(notchCustomColorData, fallback: reactiveAccent)
        }
        .onChange(of: useCustomAccentColor) { _, _ in
            NotificationCenter.default.post(name: NSNotification.Name("AccentColorChanged"), object: nil)
        }
        .onChange(of: notchCustomColorData) { _, newData in
            notchSurfaceColor = NotchColorCodec.decode(newData, fallback: reactiveAccent)
        }
    }

    private func matchesPreset(_ preset: NotchStylePreset) -> Bool {
        switch preset {
        case .oledPure:
            return notchSurfaceStyle == .pureBlack && notchBorderStyle == .none
        case .liquidRim:
            return notchSurfaceStyle == .pureBlack && notchBorderStyle == .subtleGlass
        case .accentGlow:
            return notchSurfaceStyle == .tintedOpen && notchBorderStyle == .accent
        case .musicSync:
            return notchSurfaceStyle == .tintedOpen && notchBorderStyle == .dynamicAlbum
        }
    }

    private func saveAccentColor(_ color: Color) {
        if let data = NotchColorCodec.encode(color) {
            customAccentColorData = data
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: NSNotification.Name("AccentColorChanged"), object: nil)
            }
        }
    }

    private func loadAccentColor() {
        guard let data = customAccentColorData,
              let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) else {
            return
        }
        let loaded = Color(nsColor: nsColor)
        customAccentColor = loaded
        selectedPresetColor = PresetAccentColor.allCases.first { colorsAreEqual(loaded, $0.color) }
    }

    private func colorsAreEqual(_ c1: Color, _ c2: Color) -> Bool {
        let n1 = NSColor(c1).usingColorSpace(.sRGB) ?? NSColor(c1)
        let n2 = NSColor(c2).usingColorSpace(.sRGB) ?? NSColor(c2)
        return abs(n1.redComponent - n2.redComponent) < 0.02
            && abs(n1.greenComponent - n2.greenComponent) < 0.02
            && abs(n1.blueComponent - n2.blueComponent) < 0.02
    }
}

private struct StylePresetCard: View {
    let preset: NotchStylePreset
    let isSelected: Bool
    let accentColor: Color
    let albumColor: Color
    let action: () -> Void

    @State private var isHovering = false

    private var previewBorder: Color {
        switch preset {
        case .oledPure: return .clear
        case .liquidRim: return Color.white.opacity(0.28)
        case .accentGlow: return accentColor.opacity(0.85)
        case .musicSync: return albumColor.opacity(0.85)
        }
    }

    private var previewFill: LinearGradient {
        switch preset {
        case .oledPure, .liquidRim:
            return LinearGradient(colors: [.black, .black], startPoint: .top, endPoint: .bottom)
        case .accentGlow:
            return LinearGradient(
                colors: [.black, accentColor.opacity(0.36)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .musicSync:
            return LinearGradient(
                colors: [.black, albumColor.opacity(0.42)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                // Miniature authentic notch preview
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.11, green: 0.15, blue: 0.26),
                                    Color(red: 0.08, green: 0.10, blue: 0.18)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(height: 44)

                    NotchShape(topCornerRadius: 5, bottomCornerRadius: 9)
                        .fill(previewFill)
                        .overlay(
                            NotchShape(topCornerRadius: 5, bottomCornerRadius: 9)
                                .stroke(previewBorder, lineWidth: 1.0)
                        )
                        .frame(width: 72, height: 28)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white, accentColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                            .padding(5)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.localizedTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(preset.localizedSubtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color(NSColor.controlBackgroundColor).opacity(isHovering ? 0.95 : 0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isSelected ? accentColor : Color.primary.opacity(isHovering ? 0.18 : 0.09),
                        lineWidth: isSelected ? 1.6 : 0.8
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

// MARK: - 2. Media

struct Media: View {
    @Default(.waitInterval) var waitInterval
    @Default(.mediaController) var mediaController
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var lockScreenMediaManager = LockScreenMediaPanelManager.shared
    @Default(.hideNotchOption) var hideNotchOption
    @Default(.enableSneakPeek) private var enableSneakPeek
    @Default(.sneakPeekStyles) var sneakPeekStyles
    @Default(.sliderColor) var sliderColor
    @Default(.useMusicVisualizer) var useMusicVisualizer
    @Default(.customVisualizers) var customVisualizers
    @Default(.selectedVisualizer) var selectedVisualizer

    @Default(.enableLyrics) var enableLyrics
    @Default(.showAutoMixIndicator) var showAutoMixIndicator
    @Default(.showOnLockScreen) var showOnLockScreen
    @Default(.lockScreenMediaPlayer) var lockScreenMediaPlayer
    @Default(.lockScreenPlayerStyle) var lockScreenPlayerStyle
    @Default(.lockScreenShowLyrics) var lockScreenShowLyrics
    @Default(.lockScreenMediaAmbientGlow) var lockScreenMediaAmbientGlow
    @Default(.lockScreenMediaHorizontalPosition) var lockScreenMediaHorizontalPosition
    @Default(.lockScreenMediaVerticalPosition) var lockScreenMediaVerticalPosition
    @Default(.lyricsSource) var lyricsSource
    @ObservedObject var appleMusicLyrics = AppleMusicLyricsService.shared
    @Default(.lockScreenFullScreenShowLyrics) var lockScreenFullScreenShowLyrics
    @Default(.lockScreenFullScreenHorizontalPosition) var lockScreenFullScreenHorizontalPosition
    @Default(.lockScreenFullScreenVerticalPosition) var lockScreenFullScreenVerticalPosition
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    @State private var mediaPreviewMode: NotchStudioMode = .closed
    @State private var showAdvancedMedia: Bool = false
    @State private var showLottieVisualizers: Bool = false
    @State private var selectedListVisualizer: CustomVisualizer? = nil
    @State private var isPresented: Bool = false
    @State private var name: String = ""
    @State private var url: String = ""
    @State private var speed: CGFloat = 1.0

    private var isFullScreenLayout: Bool { lockScreenPlayerStyle == .lyrics }

    private var playerHorizontalPosition: Binding<Double> {
        isFullScreenLayout ? $lockScreenFullScreenHorizontalPosition : $lockScreenMediaHorizontalPosition
    }

    private var playerVerticalPosition: Binding<Double> {
        isFullScreenLayout ? $lockScreenFullScreenVerticalPosition : $lockScreenMediaVerticalPosition
    }

    private var playerPositionIsDefault: Bool {
        if isFullScreenLayout {
            return lockScreenFullScreenHorizontalPosition == Defaults.Keys.lockScreenFullScreenHorizontalPosition.defaultValue
                && lockScreenFullScreenVerticalPosition == Defaults.Keys.lockScreenFullScreenVerticalPosition.defaultValue
        }
        return lockScreenMediaHorizontalPosition == Defaults.Keys.lockScreenMediaHorizontalPosition.defaultValue
            && lockScreenMediaVerticalPosition == Defaults.Keys.lockScreenMediaVerticalPosition.defaultValue
    }

    var body: some View {
        Form {
            // Compact Live Preview so spectrum, Sneak Peek, tint & lyrics reflect instantly
            Section {
                NotchLiveStudioView(mode: $mediaPreviewMode, allowEditing: false, showModePicker: true)
                    .padding(.vertical, 2)
            }

            Section {
                Picker("Music Source", selection: $mediaController) {
                    ForEach(availableMediaControllers) { controller in
                        Text(LocalizedStringKey(controller.rawValue)).tag(controller)
                    }
                }
                .onChange(of: mediaController) { _, _ in
                    NotificationCenter.default.post(
                        name: Notification.Name.mediaControllerChanged,
                        object: nil
                    )
                }
            } header: {
                Text("Media Source")
            } footer: {
                if MusicManager.shared.isNowPlayingDeprecated {
                    HStack {
                        Text("YouTube Music requires this third-party app to be installed: ")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                        Link(
                            "https://github.com/pear-devs/pear-desktop",
                            destination: URL(string: "https://github.com/pear-devs/pear-desktop")!
                        )
                        .font(.caption)
                        .foregroundColor(.blue)
                    }
                } else {
                    Text("'Now Playing' was the only option on previous versions and works with all media apps.")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
            }

            Section {
                Toggle("Show music live activity", isOn: $coordinator.musicLiveActivityEnabled.animation())
                Defaults.Toggle(key: .realAudioSpectrogram) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Real-time audio spectrogram")
                        Text("Animates bass on the left and treble on the right from live system audio (System Audio Recording Only, no screen access).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!coordinator.musicLiveActivityEnabled)
                Defaults.Toggle(key: .coloredSpectrogram) {
                    Text("Colored spectrogram")
                }
                Toggle("Show sneak peek on playback changes", isOn: $enableSneakPeek)
                Picker("Sneak Peek Style", selection: $sneakPeekStyles) {
                    ForEach(SneakPeekStyle.allCases) { style in
                        Text(LocalizedStringKey(style.rawValue)).tag(style)
                    }
                }
                .disabled(!enableSneakPeek)
                Defaults.Toggle(key: .showAutoMixIndicator) {
                    Text("Show Apple Music AutoMix transitions")
                }
                Button("Preview AutoMix Animation") {
                    AppleMusicAutoMixMonitor.shared.preview()
                }
                .disabled(!showAutoMixIndicator)
            } header: {
                Text("Media playback live activity")
            }

            Section {
                Defaults.Toggle(key: .enableLyrics) {
                    HStack {
                        Text("Show lyrics below artist name")
                        customBadge(text: "Beta")
                    }
                }
                Picker("Lyrics source", selection: $lyricsSource) {
                    Text("LRCLIB (open source)").tag(LyricsSource.lrclib)
                    Text("Apple Music").tag(LyricsSource.appleMusic)
                }
                Defaults.Toggle(key: .lyricsEstimateWordTiming) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Estimate word-by-word timing")
                        Text("When a song only has line-by-line lyrics, highlight words by estimating their timing instead of highlighting one line at a time.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if lyricsSource == .appleMusic {
                    if appleMusicLyrics.isSignedIn {
                        HStack {
                            Label("Signed in to Apple Music", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Spacer()
                            Button("Sign Out") {
                                appleMusicLyrics.signOut()
                                MusicManager.shared.reloadLyricsForNewSource()
                            }
                        }
                    } else {
                        HStack {
                            Label("Sign in to use Apple Music lyrics. Until then, LRCLIB is used.", systemImage: "person.crop.circle.badge.exclamationmark")
                                .foregroundStyle(.orange)
                            Spacer()
                            Button("Sign In…") {
                                AppleMusicSignInWindowController.shared.show()
                            }
                        }
                        Text("One-time sign in: click Sign In at the bottom left of the Apple Music page, then enter your Apple Account email, password and verification code. Touch ID and passkeys are not available in this window. GravityNotch then stays signed in for months.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Label("Your Apple Music session (an access token, never your Apple Account password) is kept in a private GravityNotch file rather than the keychain, so updates never ask for your password. Other users of this Mac cannot read it, but apps running in your account could. Sign Out deletes it.", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Lyrics")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("LRCLIB is a free, open source lyrics library that works for everyone. Lines are timed, and words too when the song has word sync; otherwise lyrics follow line by line unless word timing estimation is enabled.")
                    Text("Apple Music gives the exact lyrics and timing of the Music app, word by word, with the instrumental breaks. It needs an Apple Music subscription; songs outside the Apple Music catalog keep LRCLIB. It relies on the Apple Music web player, so it may stop working if Apple changes it.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section {
                Defaults.Toggle(key: .showOnLockScreen) {
                    Text("Show notch on lock screen")
                }
                Defaults.Toggle(key: .lockScreenMediaPlayer) {
                    Text("Show Gravity music player on lock screen")
                }
                .disabled(!showOnLockScreen)
                Picker(selection: $lockScreenPlayerStyle) {
                    Text("Player").tag(LockScreenPlayerStyle.player)
                    Text("Full screen lyrics").tag(LockScreenPlayerStyle.lyrics)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Lock screen layout")
                        Text("Full screen lyrics shows the player on the left and the synced lyrics on the right, like Apple Music. Tracks without lyrics show the player in the center.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!showOnLockScreen || !lockScreenMediaPlayer)
                if isFullScreenLayout {
                    Defaults.Toggle(key: .lockScreenFullScreenShowLyrics) {
                        Text("Show interactive lyrics on lock screen")
                    }
                    .disabled(!showOnLockScreen || !lockScreenMediaPlayer)
                    if #available(macOS 15.0, *) {
                        Defaults.Toggle(key: .lockScreenFullScreenLetterAnimation) {
                            Text("Animate letters as words are sung")
                        }
                        .disabled(!showOnLockScreen || !lockScreenMediaPlayer || !lockScreenFullScreenShowLyrics)
                    }
                } else {
                    Defaults.Toggle(key: .lockScreenShowLyrics) {
                        Text("Show interactive lyrics on lock screen")
                    }
                    .disabled(!showOnLockScreen || !lockScreenMediaPlayer)
                    Defaults.Toggle(key: .lockScreenHideMissingLyrics) {
                        Text("Hide lyrics when none are found")
                    }
                    .disabled(!showOnLockScreen || !lockScreenMediaPlayer || !lockScreenShowLyrics)
                    Defaults.Toggle(key: .lockScreenMediaAmbientGlow) {
                        Text("Ambient album artwork glow")
                    }
                    .disabled(!showOnLockScreen || !lockScreenMediaPlayer)
                }
                Defaults.Toggle(key: .lockScreenAnimatedArtwork) {
                    Text("Use animated artwork as lock screen wallpaper")
                }
                .disabled(!showOnLockScreen || !lockScreenMediaPlayer)
                Group {
                    Slider(value: playerHorizontalPosition, in: 0...1) {
                        Text("Horizontal position")
                    } minimumValueLabel: {
                        Image(systemName: "arrow.left")
                    } maximumValueLabel: {
                        Image(systemName: "arrow.right")
                    }
                    Slider(value: playerVerticalPosition, in: 0...1) {
                        Text("Vertical position")
                    } minimumValueLabel: {
                        Image(systemName: "arrow.down")
                    } maximumValueLabel: {
                        Image(systemName: "arrow.up")
                    }
                    if isFullScreenLayout {
                        Text("Over an animated artwork, the player stays at the bottom so the artwork remains visible.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("Reset player position") {
                        if isFullScreenLayout {
                            Defaults.reset(.lockScreenFullScreenHorizontalPosition, .lockScreenFullScreenVerticalPosition)
                        } else {
                            Defaults.reset(.lockScreenMediaHorizontalPosition, .lockScreenMediaVerticalPosition)
                        }
                    }
                    .disabled(playerPositionIsDefault)
                }
                .disabled(!showOnLockScreen || !lockScreenMediaPlayer)
                Button {
                    lockScreenMediaManager.togglePreviewOnDesktop()
                } label: {
                    Label(
                        lockScreenMediaManager.isPreviewVisible
                            ? String(localized: "Hide Lock Screen Music Preview")
                            : String(localized: "Preview Lock Screen Music Player"),
                        systemImage: lockScreenMediaManager.isPreviewVisible ? "eye.slash" : "lock.display"
                    )
                }
            } header: {
                Text("Lock Screen Music Player")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Customize the Liquid Glass player, tap-to-seek synced lyrics, and inline audio output controls shown on the lock screen.")
                    Text("Open the preview to watch the player move while you adjust its position.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            // Collapsible Advanced Media Options
            Section {
                ClickableDisclosureGroup("Advanced Media Options", isExpanded: $showAdvancedMedia) {
                    Defaults.Toggle("Player tinting", key: .playerColorTinting)
                    Defaults.Toggle(key: .lightingEffect) {
                        Text("Enable blur effect behind album art")
                    }
                    Picker("Slider color", selection: $sliderColor) {
                        ForEach(SliderColorEnum.allCases, id: \.self) { option in
                            Text(LocalizedStringKey(option.rawValue)).tag(option)
                        }
                    }

                    Stepper(value: $waitInterval, in: 0...10, step: 1) {
                        HStack {
                            Text("Media inactivity timeout")
                            Spacer()
                            Text("\(Defaults[.waitInterval], specifier: "%.0f") seconds")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Picker(
                        selection: $hideNotchOption,
                        label: HStack {
                            Text("Full screen behavior")
                            customBadge(text: "Beta")
                        }
                    ) {
                        Text("Hide for all apps").tag(HideNotchOption.always)
                        Text("Hide for media app only").tag(HideNotchOption.nowPlayingOnly)
                        Text("Never hide").tag(HideNotchOption.never)
                    }

                    Divider()
                        .padding(.vertical, 4)

                    MusicSlotConfigurationView()

                    Divider()
                        .padding(.vertical, 4)

                    ClickableDisclosureGroup("Custom vizualizers (Lottie)", isExpanded: $showLottieVisualizers) {
                        Toggle("Use music visualizer spectrogram", isOn: $useMusicVisualizer.animation())
                            .disabled(true)
                        List {
                            ForEach(customVisualizers, id: \.self) { visualizer in
                                HStack {
                                    LottieView(url: visualizer.url, speed: visualizer.speed, loopMode: .loop)
                                        .frame(width: 30, height: 30)
                                    Text(visualizer.name)
                                    Spacer(minLength: 0)
                                    if selectedVisualizer == visualizer {
                                        Text("selected")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 2)
                                .background(
                                    selectedListVisualizer == visualizer ? reactiveAccent : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 5)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedListVisualizer = selectedListVisualizer == visualizer ? nil : visualizer
                                }
                            }
                        }
                        .frame(minHeight: 100)
                        .actionBar {
                            HStack(spacing: 5) {
                                Button {
                                    name = ""
                                    url = ""
                                    speed = 1.0
                                    isPresented.toggle()
                                } label: {
                                    Image(systemName: "plus")
                                        .foregroundStyle(.secondary)
                                        .contentShape(Rectangle())
                                }
                                Divider()
                                Button {
                                    if let visualizer = selectedListVisualizer,
                                       let idx = customVisualizers.firstIndex(of: visualizer) {
                                        selectedListVisualizer = nil
                                        customVisualizers.remove(at: idx)
                                        if visualizer == selectedVisualizer, let first = customVisualizers.first {
                                            selectedVisualizer = first
                                        }
                                    }
                                } label: {
                                    Image(systemName: "minus")
                                        .foregroundStyle(.secondary)
                                        .contentShape(Rectangle())
                                }
                            }
                        }
                        .controlSize(.small)
                        .buttonStyle(.plain)
                        .overlay {
                            if customVisualizers.isEmpty {
                                Text("No custom visualizer")
                                    .foregroundStyle(Color(.secondaryLabelColor))
                                    .padding(.bottom, 22)
                            }
                        }
                        .sheet(isPresented: $isPresented) {
                            VStack(alignment: .leading) {
                                Text("Add new visualizer")
                                    .font(.largeTitle.bold())
                                    .padding(.vertical)
                                TextField("Name", text: $name)
                                TextField("Lottie JSON URL", text: $url)
                                HStack {
                                    Text("Speed")
                                    Spacer(minLength: 80)
                                    Text("\(speed, specifier: "%.1f")s")
                                        .foregroundStyle(.secondary)
                                    Slider(value: $speed, in: 0...2, step: 0.1)
                                }
                                .padding(.vertical)
                                HStack {
                                    Button {
                                        isPresented = false
                                    } label: {
                                        Text("Cancel")
                                            .frame(maxWidth: .infinity)
                                    }
                                    Button {
                                        if let parsed = URL(string: url) {
                                            let visualizer = CustomVisualizer(UUID: UUID(), name: name, url: parsed, speed: speed)
                                            if !customVisualizers.contains(visualizer) {
                                                customVisualizers.append(visualizer)
                                            }
                                        }
                                        isPresented = false
                                    } label: {
                                        Text("Add")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(name.isEmpty || URL(string: url) == nil)
                                }
                            }
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.extraLarge)
                            .padding()
                        }
                    }
                }
            }
        }
        .navigationTitle("Media")
    }

    private var availableMediaControllers: [MediaControllerType] {
        if MusicManager.shared.isNowPlayingDeprecated {
            return MediaControllerType.allCases.filter { $0 != .nowPlaying }
        } else {
            return MediaControllerType.allCases
        }
    }
}

// MARK: - 3. Modules (HUD, Shelf, Calendar, Battery, Clips, Agents, Header Tools)

struct ModulesSettingsView: View {
    // HUD & Notifications
    @Default(.hudReplacement) private var hudReplacement
    @Default(.inlineHUD) private var inlineHUD
    @Default(.enableGradient) private var enableGradient
    @Default(.optionKeyAction) private var optionKeyAction
    @Default(.showBluetoothAudioLiveActivity) private var showBluetoothAudioLiveActivity
    @Default(.showListeningModeLiveActivity) private var showListeningModeLiveActivity
    @Default(.showFocusLiveActivity) private var showFocusLiveActivity
    @Default(.showUniversalClipboardLiveActivity) private var showUniversalClipboardLiveActivity
    @Default(.showInputSourceLiveActivity) private var showInputSourceLiveActivity
    @ObservedObject private var mediaKeyInterceptor = MediaKeyInterceptor.shared
    @ObservedObject private var bluetoothAudioManager = BluetoothAudioLiveActivityManager.shared
    @State private var accessibilityAuthorized = MediaKeyInterceptor.shared.isAccessibilityGranted

    // Shelf
    @Default(.boringShelf) private var boringShelf
    @Default(.expandedDragDetection) private var expandedDragDetection
    @Default(.quickShareProvider) private var quickShareProvider
    @StateObject private var quickShareService = QuickShareService.shared

    // Calendar
    @ObservedObject private var calendarManager = CalendarManager.shared
    @Default(.showCalendar) private var showCalendar

    // Battery
    @Default(.showBatteryIndicator) private var showBatteryIndicator

    // Clips
    @Default(.showClipboardTab) private var showClipboardTab
    @Default(.clipboardHistoryLimit) private var clipboardHistoryLimit

    // Coding Agents
    @Default(.showAgentsTab) private var showAgentsTab
    @Default(.enableAgentLiveActivity) private var enableAgentLiveActivity

    // Header tools & Mirror
    @Default(.mirrorShape) private var mirrorShape
    @Default(.showTimerButton) private var showTimerButton
    @Default(.showCaffeineButton) private var showCaffeineButton

    // Expanded disclosure states
    @State private var expandHUD: Bool = false
    @State private var expandShelf: Bool = false
    @State private var expandCalendar: Bool = false
    @State private var expandBattery: Bool = false
    @State private var expandClips: Bool = false
    @State private var expandAgents: Bool = false
    @State private var expandTools: Bool = false

    private var systemBannerHidingUnsupported: Bool {
        if #available(macOS 27, *) { return true }
        return false
    }

    private var selectedShareProvider: QuickShareProvider? {
        quickShareService.availableProviders.first(where: { $0.id == quickShareProvider })
    }

    var body: some View {
        let isAuthorized = mediaKeyInterceptor.isAccessibilityGranted && accessibilityAuthorized

        Form {
            // 1. HUD & System Notifications
            Section {
                ModuleCardHeader(
                    icon: "dial.medium.fill",
                    color: .blue,
                    title: "HUD & System Notifications",
                    subtitle: "Custom volume, brightness, AirPods, Focus and Handoff overlays"
                ) {
                    Defaults.Toggle("", key: .hudReplacement)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(!isAuthorized)
                }

                if !isAuthorized {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("Accessibility permission required")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                        Text("Accessibility access is required to replace the system HUD.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 {
                            Text("On macOS 27, this permission is called Device Control and Data Access, in System Settings > Privacy & Security.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 10) {
                            Button("Open System Settings") {
                                mediaKeyInterceptor.openAccessibilitySystemSettings()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            Button("Request Accessibility") {
                                mediaKeyInterceptor.requestAccessibilityAuthorization()
                            }
                            .controlSize(.small)
                        }
                    }
                    .padding(.vertical, 4)
                }

                ClickableDisclosureGroup("Configure HUD & Notifications", isExpanded: $expandHUD) {
                    NotchLiveStudioView(mode: .constant(.hud), allowEditing: false, showModePicker: false)
                        .padding(.vertical, 4)

                    HStack {
                        Circle()
                            .fill(
                                mediaKeyInterceptor.isTapActive
                                    ? Color.green
                                    : (mediaKeyInterceptor.isDisabledBySafetyTimeout || mediaKeyInterceptor.isDegradedMode
                                        ? Color.orange : Color.gray)
                            )
                            .frame(width: 8, height: 8)
                        Text("Event tap status")
                        Spacer()
                        if mediaKeyInterceptor.isTapActive {
                            if mediaKeyInterceptor.safetyRemainingSeconds > 0 {
                                Text("Active (\(mediaKeyInterceptor.safetyRemainingSeconds)s)")
                                    .foregroundStyle(.green)
                            } else {
                                Text("Active")
                                    .foregroundStyle(.green)
                            }
                        } else if mediaKeyInterceptor.isDisabledBySafetyTimeout {
                            Text("Auto-disabled after 30s (Safety mode)")
                                .foregroundStyle(.orange)
                        } else if !isAuthorized {
                            Text("Permission required (Apple HUD active)")
                                .foregroundStyle(.orange)
                        } else {
                            Text("Inactive")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Group {
                        Picker("HUD style", selection: $inlineHUD) {
                            Text("Default").tag(false)
                            Text("Inline").tag(true)
                        }
                        .onChange(of: inlineHUD) { _, isInline in
                            if isInline {
                                withAnimation {
                                    Defaults[.systemEventIndicatorShadow] = false
                                    Defaults[.enableGradient] = false
                                }
                            }
                        }

                        Picker("Progress bar style", selection: $enableGradient) {
                            Text("Hierarchical").tag(false)
                            Text("Gradient").tag(true)
                        }
                        Defaults.Toggle(key: .systemEventIndicatorShadow) {
                            Text("Enable glowing effect")
                        }
                        Defaults.Toggle(key: .systemEventIndicatorUseAccent) {
                            Text("Tint progress bar with accent color")
                        }
                        Defaults.Toggle(key: .showClosedNotchHUDPercentage) {
                            Text("Show percentage")
                        }
                        Defaults.Toggle(key: .showOpenNotchHUD) {
                            HStack {
                                Text("Show HUD in open notch")
                                customBadge(text: "Beta")
                            }
                        }
                        Defaults.Toggle(key: .showOpenNotchHUDPercentage) {
                            Text("Show percentage in open notch")
                        }
                        .disabled(!Defaults[.showOpenNotchHUD])
                        Picker("Option key behaviour", selection: $optionKeyAction) {
                            ForEach(OptionKeyAction.allCases) { opt in
                                Text(LocalizedStringKey(opt.rawValue)).tag(opt)
                            }
                        }
                    }
                    .disabled(!hudReplacement)

                    Divider()
                        .padding(.vertical, 4)

                    // AirPods & Bluetooth
                    Text("AirPods & Bluetooth")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Defaults.Toggle(key: .showBluetoothAudioLiveActivity) {
                        Text("Show AirPods & Bluetooth Live Activity")
                    }
                    Defaults.Toggle(key: .showListeningModeLiveActivity) {
                        Text("Show AirPods listening mode changes")
                    }
                    HStack(spacing: 10) {
                        Button("Preview AirPods Animation") {
                            BluetoothAudioLiveActivityManager.shared.previewLiveActivity()
                        }
                        .disabled(!showBluetoothAudioLiveActivity)
                        Button("Preview Listening Mode Animation") {
                            AirPodsListeningModeMonitor.shared.preview()
                        }
                        .disabled(!showListeningModeLiveActivity)
                    }

                    if showBluetoothAudioLiveActivity {
                        if systemBannerHidingUnsupported {
                            VStack(alignment: .leading, spacing: 4) {
                                Label("macOS 27 no longer lets apps hide Apple's AirPods banner: it shows next to GravityNotch's animation.", systemImage: "info.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Link("Learn more", destination: URL(string: "https://github.com/adrielakak/GravityNotch/issues/18")!)
                                    .font(.caption)
                            }
                        } else if bluetoothAudioManager.canSuppressSystemBanner {
                            Label("Automatic macOS banner dismissal active", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.green)
                        } else if bluetoothAudioManager.axGrantedPendingRestart {
                            HStack {
                                Label("Accessibility granted for this build: restart to hide Apple's Bluetooth banner.", systemImage: "arrow.clockwise.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.blue)
                                Spacer()
                                Button("Restart Now") {
                                    ApplicationRelauncher.restart()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Grant Accessibility access to automatically hide Apple's Bluetooth notification.", systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                                HStack(spacing: 8) {
                                    Button("Request Accessibility") {
                                        mediaKeyInterceptor.requestAccessibilityAuthorization()
                                        bluetoothAudioManager.refreshBannerSuppressorStatus()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    Button("Open System Settings") {
                                        mediaKeyInterceptor.openAccessibilitySystemSettings()
                                    }
                                    Button("Reveal in Finder") {
                                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                                    }
                                }
                                .controlSize(.small)
                            }
                        }
                    }

                    Divider()
                        .padding(.vertical, 4)

                    // Focus, Handoff Clipboard, Keyboard Input
                    Text("System Notifications")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Defaults.Toggle(key: .showFocusLiveActivity) {
                        Text("Show Focus mode changes")
                    }
                    Defaults.Toggle(key: .showUniversalClipboardLiveActivity) {
                        Text("Show Universal Clipboard from iPhone")
                    }
                    Defaults.Toggle(key: .showInputSourceLiveActivity) {
                        Text("Show keyboard language changes")
                    }
                    HStack(spacing: 10) {
                        Button("Preview Focus Animation") {
                            SystemNotificationMonitor.shared.previewFocus()
                        }
                        .disabled(!showFocusLiveActivity)
                        Button("Preview Universal Clipboard") {
                            SystemNotificationMonitor.shared.previewUniversalClipboard()
                        }
                        .disabled(!showUniversalClipboardLiveActivity)
                    }
                }
            }

            // 2. Shelf
            Section {
                ModuleCardHeader(
                    icon: "tray.fill",
                    color: .indigo,
                    title: "Shelf",
                    subtitle: "Drop files onto the notch for quick access and AirDrop sharing"
                ) {
                    Defaults.Toggle("", key: .boringShelf)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                ClickableDisclosureGroup("Configure Shelf", isExpanded: $expandShelf) {
                    Group {
                        Defaults.Toggle(key: .openShelfByDefault) {
                            Text("Open shelf by default if items are present")
                        }
                        Defaults.Toggle(key: .expandedDragDetection) {
                            Text("Expanded drag detection area")
                        }
                        .onChange(of: expandedDragDetection) {
                            NotificationCenter.default.post(name: .expandedDragDetectionChanged, object: nil)
                        }
                        Defaults.Toggle(key: .copyOnDrag) {
                            Text("Copy items on drag")
                        }
                        Defaults.Toggle(key: .autoRemoveShelfItems) {
                            Text("Remove from shelf after dragging")
                        }

                        Picker("Quick Share Service", selection: $quickShareProvider) {
                            ForEach(quickShareService.availableProviders, id: \.id) { provider in
                                HStack {
                                    Group {
                                        if let imgData = provider.imageData, let nsImg = NSImage(data: imgData) {
                                            Image(nsImage: nsImg)
                                                .resizable()
                                                .aspectRatio(contentMode: .fit)
                                        } else {
                                            Image(systemName: "square.and.arrow.up")
                                        }
                                    }
                                    .frame(width: 16, height: 16)
                                    Text(provider.id)
                                }
                                .tag(provider.id)
                            }
                        }
                        .pickerStyle(.menu)

                        if let selectedShareProvider {
                            Text("Currently selected: \(selectedShareProvider.id)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(!boringShelf)
                }
            }

            // 3. Calendar & Reminders
            Section {
                ModuleCardHeader(
                    icon: "calendar",
                    color: .red,
                    title: "Calendar & Reminders",
                    subtitle: "See upcoming events and reminders right inside the expanded notch"
                ) {
                    Defaults.Toggle("", key: .showCalendar)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                ClickableDisclosureGroup("Configure Calendar & Reminders", isExpanded: $expandCalendar) {
                    Group {
                        Defaults.Toggle(key: .hideCompletedReminders) {
                            Text("Hide completed reminders")
                        }
                        Defaults.Toggle(key: .hideAllDayEvents) {
                            Text("Hide all-day events")
                        }
                        Defaults.Toggle(key: .autoScrollToNextEvent) {
                            Text("Auto-scroll to next event")
                        }
                        Defaults.Toggle(key: .showFullEventTitles) {
                            Text("Always show full event titles")
                        }

                        Divider()
                            .padding(.vertical, 4)

                        Text("Calendars")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if calendarManager.calendarAuthorizationStatus != .fullAccess {
                            HStack {
                                Text("Calendar access is denied. Please enable it in System Settings.")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                                Spacer()
                                Button("Open Calendar Settings") {
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                                .controlSize(.small)
                            }
                        } else {
                            ForEach(calendarManager.eventCalendars, id: \.id) { calendar in
                                Toggle(
                                    isOn: Binding(
                                        get: { calendarManager.getCalendarSelected(calendar) },
                                        set: { isSelected in
                                            Task {
                                                await calendarManager.setCalendarSelected(calendar, isSelected: isSelected)
                                            }
                                        }
                                    )
                                ) {
                                    Text(calendar.title)
                                }
                                .tint(lighterColor(from: calendar.color))
                            }
                        }

                        Divider()
                            .padding(.vertical, 4)

                        Text("Reminders")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if calendarManager.reminderAuthorizationStatus != .fullAccess {
                            HStack {
                                Text("Reminder access is denied. Please enable it in System Settings.")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                                Spacer()
                                Button("Open Reminder Settings") {
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                                .controlSize(.small)
                            }
                        } else {
                            ForEach(calendarManager.reminderLists, id: \.id) { calendar in
                                Toggle(
                                    isOn: Binding(
                                        get: { calendarManager.getCalendarSelected(calendar) },
                                        set: { isSelected in
                                            Task {
                                                await calendarManager.setCalendarSelected(calendar, isSelected: isSelected)
                                            }
                                        }
                                    )
                                ) {
                                    Text(calendar.title)
                                }
                                .tint(lighterColor(from: calendar.color))
                            }
                        }
                    }
                    .disabled(!showCalendar)
                }
            }

            // 4. Battery
            Section {
                ModuleCardHeader(
                    icon: "battery.100percent.bolt",
                    color: .green,
                    title: "Battery",
                    subtitle: "Live battery indicator, percentage and power alerts in the notch"
                ) {
                    Defaults.Toggle("", key: .showBatteryIndicator)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                ClickableDisclosureGroup("Configure Battery", isExpanded: $expandBattery) {
                    Defaults.Toggle(key: .showPowerStatusNotifications) {
                        Text("Show power status notifications")
                    }
                    Defaults.Toggle(key: .showBatteryPercentage) {
                        Text("Show battery percentage")
                    }
                    Defaults.Toggle(key: .showPowerStatusIcons) {
                        Text("Show power status icons")
                    }
                }
            }

            // 5. Clips (Clipboard History)
            Section {
                ModuleCardHeader(
                    icon: "doc.on.clipboard.fill",
                    color: .orange,
                    title: "Clips",
                    subtitle: "Keep a searchable clipboard history right inside your notch"
                ) {
                    Defaults.Toggle("", key: .showClipboardTab)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                ClickableDisclosureGroup("Configure Clips", isExpanded: $expandClips) {
                    Group {
                        Picker("Clipboard history size", selection: $clipboardHistoryLimit) {
                            ForEach(ClipboardHistoryManager.historyLimitOptions, id: \.self) { size in
                                Text("\(size) items").tag(size)
                            }
                        }
                        Defaults.Toggle(key: .persistClipboardHistory) {
                            Text("Keep Clips history after restart")
                        }
                        Text("Pinned items are never removed. Passwords and other concealed items are never recorded.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .disabled(!showClipboardTab)
                }
            }

            // 6. Coding Agents (AI)
            Section {
                ModuleCardHeader(
                    icon: "sparkles",
                    color: .purple,
                    title: "Coding Agents",
                    subtitle: "Track live Claude Code, Antigravity and Codex sessions in the notch"
                ) {
                    Defaults.Toggle("", key: .showAgentsTab)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                ClickableDisclosureGroup("Configure Coding Agents", isExpanded: $expandAgents) {
                    Defaults.Toggle(key: .enableAgentLiveActivity) {
                        Text("Show live coding agents in closed notch")
                    }
                    Defaults.Toggle(key: .agentSpeechBubbles) {
                        Text("Speech bubble when an agent finishes or needs you")
                    }
                    Defaults.Toggle(key: .prioritizeAgentsOverPausedMusic) {
                        Text("Prioritize agents when music is paused")
                    }
                    .disabled(!enableAgentLiveActivity)
                    Defaults.Toggle(key: .openAgentsTabWhileWorking) {
                        Text("Open the Agents tab while an agent is working")
                    }
                    .disabled(!showAgentsTab)
                }
            }

            // 7. Quick Header Tools & Mirror
            Section {
                ModuleCardHeader(
                    icon: "wrench.and.screwdriver.fill",
                    color: .teal,
                    title: "Header Quick Tools",
                    subtitle: "Toggle Mirror camera, OCR capture, Caffeine, Timer and Settings icon"
                ) {
                    EmptyView()
                }

                ClickableDisclosureGroup("Configure Header Tools", isExpanded: $expandTools) {
                    Defaults.Toggle(key: .showMirror) {
                        Text("Enable boring mirror")
                    }
                    .disabled(AVCaptureDevice.default(for: .video) == nil)
                    Picker("Mirror shape", selection: $mirrorShape) {
                        Text("Circle").tag(MirrorShapeEnum.circle)
                        Text("Square").tag(MirrorShapeEnum.rectangle)
                    }
                    Defaults.Toggle(key: .showOCRButton) {
                        Text("Show OCR button in notch")
                    }
                    Toggle("Show Caffeine button in notch", isOn: $showCaffeineButton)
                        .onChange(of: showCaffeineButton) { _, enabled in
                            if !enabled { CaffeineManager.shared.deactivate() }
                        }
                    Toggle("Show timer button in notch", isOn: $showTimerButton)
                        .onChange(of: showTimerButton) { _, enabled in
                            if !enabled { NotchTimerManager.shared.cancel() }
                        }
                    Defaults.Toggle(key: .settingsIconInNotch) {
                        Text("Show settings icon in notch")
                    }
                }
            }
        }
        .navigationTitle("Modules")
        .task {
            accessibilityAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized()
            bluetoothAudioManager.refreshBannerSuppressorStatus()
            await QuickShareService.shared.discoverAvailableProviders()
            await calendarManager.checkCalendarAuthorization()
            await calendarManager.checkReminderAuthorization()
        }
        .onAppear {
            XPCHelperClient.shared.startMonitoringAccessibilityAuthorization()
            bluetoothAudioManager.refreshBannerSuppressorStatus()
        }
        .onDisappear {
            XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization()
        }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { notification in
            if let granted = notification.userInfo?["granted"] as? Bool {
                accessibilityAuthorized = granted
            }
            bluetoothAudioManager.refreshBannerSuppressorStatus()
        }
    }
}

private struct ClickableDisclosureGroup<Content: View>: View {
    let title: LocalizedStringKey
    @Binding var isExpanded: Bool
    @ViewBuilder let content: () -> Content

    init(
        _ title: LocalizedStringKey,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self._isExpanded = isExpanded
        self.content = content
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            content()
        } label: {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text(title)
                        .foregroundStyle(.primary)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ModuleCardHeader<Trailing: View>: View {
    let icon: String
    let color: Color
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(color.opacity(0.16))
                    .frame(width: 28, height: 28)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 16)
            trailing()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 4. General (System, Behavior, Gestures & Shortcuts)

struct GeneralSettings: View {
    @State private var screens: [(uuid: String, name: String)] = NSScreen.screens.compactMap { screen in
        guard let uuid = screen.displayUUID else { return nil }
        return (uuid, screen.localizedName)
    }
    @ObservedObject var coordinator = BoringViewCoordinator.shared

    @Default(.appLanguage) var appLanguage
    @Default(.gestureSensitivity) var gestureSensitivity
    @Default(.minimumHoverDuration) var minimumHoverDuration
    @Default(.showOnAllDisplays) var showOnAllDisplays
    @Default(.automaticallySwitchDisplay) var automaticallySwitchDisplay
    @Default(.enableGestures) var enableGestures
    @Default(.openNotchOnHover) var openNotchOnHover
    @State private var needsLanguageRestart: Bool = false

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: $appLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.localizedName).tag(lang)
                    }
                }
                .onChange(of: appLanguage) { _, newValue in
                    AppLanguage.apply(newValue)
                    needsLanguageRestart = true
                }
                if needsLanguageRestart {
                    HStack {
                        Text("Restart GravityNotch to apply the new language.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Relaunch Now") {
                            ApplicationRelauncher.restart()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                Toggle(isOn: Binding(
                    get: { Defaults[.menubarIcon] },
                    set: { Defaults[.menubarIcon] = $0 }
                )) {
                    Text("Show menu bar icon")
                }
                LaunchAtLogin.Toggle(String(localized: "Launch at login"))
                Defaults.Toggle(key: .showOnAllDisplays) {
                    Text("Show on all displays")
                }
                .onChange(of: showOnAllDisplays) {
                    NotificationCenter.default.post(name: .showOnAllDisplaysChanged, object: nil)
                }
                Picker("Preferred display", selection: $coordinator.preferredScreenUUID) {
                    ForEach(screens, id: \.uuid) { screen in
                        Text(screen.name).tag(screen.uuid as String?)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
                    screens = NSScreen.screens.compactMap { screen in
                        guard let uuid = screen.displayUUID else { return nil }
                        return (uuid, screen.localizedName)
                    }
                }
                .disabled(showOnAllDisplays)

                Defaults.Toggle(key: .automaticallySwitchDisplay) {
                    Text("Automatically switch displays")
                }
                .onChange(of: automaticallySwitchDisplay) {
                    NotificationCenter.default.post(name: .automaticallySwitchDisplayChanged, object: nil)
                }
                .disabled(showOnAllDisplays)
            } header: {
                Text("System features")
            }

            Section {
                Defaults.Toggle(key: .openNotchOnHover) {
                    Text("Open notch on hover")
                }
                if openNotchOnHover {
                    Slider(value: $minimumHoverDuration, in: 0...1, step: 0.1) {
                        HStack {
                            Text("Hover delay")
                            Spacer()
                            Text("\(minimumHoverDuration, specifier: "%.1f")s")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onChange(of: minimumHoverDuration) {
                        NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
                    }
                }
                Defaults.Toggle(key: .enableHaptics) {
                    Text("Enable haptic feedback")
                }
            } header: {
                Text("Notch behavior")
            }

            Section {
                Defaults.Toggle(key: .enableGestures) {
                    Text("Enable gestures")
                }
                .disabled(!openNotchOnHover)

                if enableGestures {
                    Defaults.Toggle(key: .closeGestureEnabled) {
                        Text("Close gesture")
                    }
                    Slider(value: $gestureSensitivity, in: 100...300, step: 100) {
                        HStack {
                            Text("Gesture sensitivity")
                            Spacer()
                            Text(
                                Defaults[.gestureSensitivity] == 100
                                    ? String(localized: "High")
                                    : Defaults[.gestureSensitivity] == 200
                                        ? String(localized: "Medium")
                                        : String(localized: "Low")
                            )
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Gesture control")
                    customBadge(text: "Beta")
                }
            } footer: {
                Text("Two-finger swipe up on notch to close, two-finger swipe down on notch to open when **Open notch on hover** option is disabled")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }

            Section {
                KeyboardShortcuts.Recorder("Toggle Notch Open:", name: .toggleNotchOpen)
                KeyboardShortcuts.Recorder("Toggle Sneak Peek:", name: .toggleSneakPeek)
                KeyboardShortcuts.Recorder("Toggle Clips:", name: .clipboardHistoryPanel)
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("Sneak Peek shows the media title and artist under the notch for a few seconds.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
        }
        .navigationTitle("General")
        .onChange(of: openNotchOnHover) {
            if !openNotchOnHover {
                enableGestures = true
            }
        }
    }
}

// MARK: - 5. Advanced & About

struct Advanced: View {
    let updaterController: SPUStandardUpdaterController

    @Default(.hudReplacement) private var hudReplacement
    @Default(.hudTapSafetyTimeout) private var hudTapSafetyTimeout
    @ObservedObject private var mediaKeyInterceptor = MediaKeyInterceptor.shared
    @State private var showBuildNumber: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Defaults.Toggle(key: .showOnLockScreen) {
                        Text("Show notch on lock screen")
                    }
                    Defaults.Toggle(key: .hideFromScreenRecording) {
                        Text("Hide from screen recording")
                    }
                    Defaults.Toggle(key: .extendHoverArea) {
                        Text("Extend hover area")
                    }
                    Defaults.Toggle(key: .hideTitleBar) {
                        Text("Hide title bar")
                    }
                } header: {
                    Text("Window Behavior")
                }

                Section {
                    Toggle("Safety debug mode (auto-disable tap after 30s)", isOn: $hudTapSafetyTimeout)
                        .onChange(of: hudTapSafetyTimeout) { _, newValue in
                            mediaKeyInterceptor.updateSafetyDebugMode(newValue)
                        }

                    if mediaKeyInterceptor.isDisabledBySafetyTimeout && mediaKeyInterceptor.isAccessibilityGranted && hudReplacement {
                        HStack {
                            Text("The active media key tap was disabled by the 30s safety timer.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Re-arm 30s tap") {
                                mediaKeyInterceptor.rearmSafetyTap()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                } header: {
                    Text("Safety & Diagnostics")
                }

                UpdaterSettingsView(updater: updaterController.updater)

                Section {
                    HStack {
                        Text("Release name")
                        Spacer()
                        Text(Defaults[.releaseName])
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Version")
                        Spacer()
                        if showBuildNumber {
                            Text("(\(Bundle.main.buildVersionNumber ?? ""))")
                                .foregroundStyle(.secondary)
                        }
                        Text(Bundle.main.releaseVersionNumber ?? "unknown")
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation {
                            showBuildNumber.toggle()
                        }
                    }

                    HStack {
                        CheckForUpdatesView(updater: updaterController.updater)
                        Spacer()
                        Button {
                            if let url = URL(string: "https://github.com/adrielakak/GravityNotch") {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image("Github")
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 15)
                                Text("GitHub")
                            }
                        }
                    }
                } header: {
                    Text("About")
                }
            }

            VStack(spacing: 0) {
                Divider()
                Text("Made with 🫶🏻 by not so boring not.people")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 7)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle("Advanced")
    }
}

// MARK: - Shared Settings Components & Helpers

enum PresetAccentColor: String, CaseIterable, Identifiable {
    case blue = "Blue"
    case purple = "Purple"
    case pink = "Pink"
    case red = "Red"
    case orange = "Orange"
    case yellow = "Yellow"
    case green = "Green"
    case graphite = "Graphite"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blue: return Color(red: 0.0, green: 0.478, blue: 1.0)
        case .purple: return Color(red: 0.686, green: 0.322, blue: 0.871)
        case .pink: return Color(red: 1.0, green: 0.176, blue: 0.333)
        case .red: return Color(red: 1.0, green: 0.271, blue: 0.227)
        case .orange: return Color(red: 1.0, green: 0.584, blue: 0.0)
        case .yellow: return Color(red: 1.0, green: 0.8, blue: 0.0)
        case .green: return Color(red: 0.4, green: 0.824, blue: 0.176)
        case .graphite: return Color(red: 0.557, green: 0.557, blue: 0.576)
        }
    }
}

struct AccentCircleButton: View {
    let isSelected: Bool
    let color: Color
    var isSystemDefault: Bool = false
    var isMulticolor: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 26, height: 26)
                Circle()
                    .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                    .frame(width: 26, height: 26)
                if isSelected {
                    Circle()
                        .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                        .frame(width: 21, height: 21)
                }
            }
        }
        .buttonStyle(.plain)
        .help(isSystemDefault ? "Use your macOS system accent color" : "")
    }
}

func lighterColor(from nsColor: NSColor, amount: CGFloat = 0.14) -> Color {
    let srgb = nsColor.usingColorSpace(.sRGB) ?? nsColor
    var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    srgb.getRed(&r, green: &g, blue: &b, alpha: &a)

    func lighten(_ c: CGFloat) -> CGFloat {
        min(max(c + (1.0 - c) * amount, 0), 1)
    }

    return Color(red: Double(lighten(r)), green: Double(lighten(g)), blue: Double(lighten(b)), opacity: Double(a))
}

func proFeatureBadge() -> some View {
    Text("Upgrade to Pro")
        .foregroundStyle(Color(red: 0.545, green: 0.196, blue: 0.98))
        .font(.footnote.bold())
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 4).stroke(
                Color(red: 0.545, green: 0.196, blue: 0.98), lineWidth: 1))
}

func comingSoonTag() -> some View {
    Text("Coming soon")
        .foregroundStyle(.secondary)
        .font(.footnote.bold())
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(Color(nsColor: .secondarySystemFill))
        .clipShape(.capsule)
}

func customBadge(text: String) -> some View {
    Text(LocalizedStringKey(text))
        .foregroundStyle(.secondary)
        .font(.footnote.bold())
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(Color(nsColor: .secondarySystemFill))
        .clipShape(.capsule)
}

func warningBadge(_ text: String, _ description: String) -> some View {
    Section {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 22))
                .foregroundStyle(.yellow)
            VStack(alignment: .leading) {
                Text(text)
                    .font(.headline)
                Text(description)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

#Preview {
    SettingsView()
}
