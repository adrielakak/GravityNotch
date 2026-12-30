//
//  NotchLiveStudioView.swift
//  boringNotch
//
//  Interactive 1:1 WYSIWYG live preview of GravityNotch inside Settings:
//  - Renders the real 640x190 open notch layout scaled smoothly to the stage width
//  - Drag & drop tabs, header tools, and music controls directly on the notch
//  - Instant real-time preview of colors, borders, glow, spectrum, Sneak Peek, and HUD styles
//

import AppKit
import Defaults
import SwiftUI
import UniformTypeIdentifiers

enum NotchStudioMode: String, CaseIterable, Identifiable {
    case open
    case closed
    case hud

    var id: String { rawValue }

    var localizedTitle: LocalizedStringKey {
        switch self {
        case .open: return "Studio.Mode.Open"
        case .closed: return "Closed"
        case .hud: return "HUD"
        }
    }
}

struct NotchLiveStudioView: View {
    @Binding var mode: NotchStudioMode
    var allowEditing: Bool = true
    var showModePicker: Bool = true

    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject private var caffeine = CaffeineManager.shared
    @ObservedObject private var notchTimer = NotchTimerManager.shared
    @ObservedObject private var calendarManager = CalendarManager.shared
    @ObservedObject private var playingNext = PlayingNextManager.shared
    @ObservedObject private var audioRouting = AudioOutputRoutingMenu.shared

    // Surface & visual tokens
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData
    @Default(.notchSurfaceStyle) private var notchSurfaceStyle
    @Default(.notchBorderStyle) private var notchBorderStyle
    @Default(.notchCustomColorData) private var notchCustomColorData
    @Default(.notchTintIntensity) private var notchTintIntensity
    @Default(.enableShadow) private var enableShadow
    @Default(.cornerRadiusScaling) private var cornerRadiusScaling
    @Default(.lightingEffect) private var lightingEffect
    @Default(.coloredSpectrogram) private var coloredSpectrogram
    @Default(.playerColorTinting) private var playerColorTinting
    @Default(.sliderColor) private var sliderColor
    @Default(.showCalendar) private var showCalendar
    @Default(.enableLyrics) private var enableLyrics
    @Default(.showBatteryPercentage) private var showBatteryPercentage
    @Default(.showPowerStatusIcons) private var showPowerStatusIcons
    @Default(.hideCompletedReminders) private var hideCompletedReminders
    @Default(.hideAllDayEvents) private var hideAllDayEvents
    @Default(.showFullEventTitles) private var showFullEventTitles

    // Order & visibility
    @Default(.notchTabsOrder) private var notchTabsOrder
    @Default(.notchHeaderRightOrder) private var headerRightOrder
    @Default(.musicControlSlots) private var musicControlSlots
    @Default(.boringShelf) private var boringShelf
    @Default(.showClipboardTab) private var showClipboardTab
    @Default(.showAgentsTab) private var showAgentsTab
    @Default(.showMirror) private var showMirror
    @Default(.showOCRButton) private var showOCRButton
    @Default(.showCaffeineButton) private var showCaffeineButton
    @Default(.showTimerButton) private var showTimerButton
    @Default(.settingsIconInNotch) private var settingsIconInNotch
    @Default(.showBatteryIndicator) private var showBatteryIndicator
    @Default(.headerButtonColorMode) private var headerButtonColorMode
    @Default(.headerToolCustomColors) private var headerToolCustomColors

    // Closed / HUD preview toggles
    @Default(.enableSneakPeek) private var enableSneakPeek
    @Default(.sneakPeekStyles) private var sneakPeekStyles
    @Default(.enableAgentLiveActivity) private var enableAgentLiveActivity
    @Default(.enableDuoGlanceMode) private var enableDuoGlanceMode
    @Default(.enableClosedNotchLyrics) private var enableClosedNotchLyrics
    @Default(.showAudioChainBadge) private var showAudioChainBadge
    @Default(.showFocusLiveActivity) private var showFocusLiveActivity
    @Default(.inlineHUD) private var inlineHUD
    @Default(.enableGradient) private var enableGradient
    @Default(.systemEventIndicatorShadow) private var systemEventIndicatorShadow
    @Default(.systemEventIndicatorUseAccent) private var systemEventIndicatorUseAccent
    @Default(.showClosedNotchHUDPercentage) private var showClosedNotchHUDPercentage

    @State private var stageWidth: CGFloat = 576
    @State private var activePreviewTab: NotchTabItem = .home
    @State private var hoveredTab: NotchTabItem? = nil
    @State private var hoveredTool: NotchHeaderTool? = nil
    @State private var hoveredSlotIndex: Int? = nil
    @State private var simulateSneakPeek: Bool = false
    @State private var simulateDuoGlance: Bool = false
    @State private var previewHUDVolume: CGFloat = 0.68
    @State private var previewPlaying: Bool = true
    @State private var showControlsPalette: Bool = false

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "E"
        return f
    }()

    private var openScale: CGFloat {
        let available = max(360, stageWidth - 20)
        return min(1.0, available / openNotchSize.width)
    }

    private var stageHeight: CGFloat {
        switch mode {
        case .open:
            return ceil(openNotchSize.height * openScale) + 26
        case .closed:
            return simulateSneakPeek && enableSneakPeek && sneakPeekStyles == .standard ? 112 : 90
        case .hud:
            return inlineHUD ? 90 : 122
        }
    }

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    private var reactiveAccentBackground: Color {
        if useCustomAccentColor, let data = customAccentColorData,
           let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            return Color(nsColor: nsColor.withSystemEffect(.disabled))
        }
        return reactiveAccent.opacity(0.25)
    }

    private var albumAccent: Color {
        if musicManager.albumArt !== defaultImage {
            return Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.62)
        }
        return Color(red: 0.34, green: 0.58, blue: 1.0)
    }

    private var hasRealArtwork: Bool {
        musicManager.albumArt !== defaultImage
    }

    private var previewTitle: String {
        let t = musicManager.songTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t == "I'm Handsome" || t == "Not Playing" {
            return "Midnight City"
        }
        return t
    }

    private var previewArtist: String {
        let a = musicManager.artistName.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty || a == "Me" || a == "Unknown" {
            return "M83"
        }
        return a
    }

    private var previewLyricLine: String {
        if musicManager.isFetchingLyrics {
            return String(localized: "Loading lyrics…")
        }
        if !musicManager.syncedLyrics.isEmpty {
            let line = musicManager.lyricLine(at: musicManager.estimatedPlaybackPosition())
            if !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return line
            }
        }
        let trimmed = musicManager.currentLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed.replacingOccurrences(of: "\n", with: " ")
        }
        if hasRealArtwork || musicManager.isPlaying {
            return String(localized: "No lyrics found")
        }
        return "Waiting in a car, waiting for a ride in the dark…"
    }

    private var previewDuration: Double {
        let d = musicManager.songDuration
        return (d.isFinite && d > 1) ? d : 127
    }

    private var previewElapsed: Double {
        let d = musicManager.songDuration
        if d.isFinite && d > 1 {
            return min(max(musicManager.estimatedPlaybackPosition(), 0), d)
        }
        return 74
    }

    var body: some View {
        VStack(spacing: 10) {
            if showModePicker {
                studioTopBar
            }

            // Realistic MacBook top-bezel stage
            ZStack(alignment: .top) {
                stageBackdrop

                // Simulated translucent macOS menu bar anchored cleanly to screen edges
                menuBarBackdrop

                // Live interactive notch at 1:1 proportions
                Group {
                    switch mode {
                    case .open:
                        openNotchScaledPreview
                    case .closed:
                        closedNotchPreview
                    case .hud:
                        hudNotchPreview
                    }
                }
                .animation(.spring(response: 0.36, dampingFraction: 0.86), value: mode)
                .animation(.spring(response: 0.32, dampingFraction: 0.88), value: notchSurfaceStyle)
                .animation(.spring(response: 0.32, dampingFraction: 0.88), value: notchBorderStyle)
                .animation(.spring(response: 0.32, dampingFraction: 0.88), value: simulateSneakPeek)
                .animation(.spring(response: 0.34, dampingFraction: 0.94), value: simulateDuoGlance)
                .animation(.spring(response: 0.34, dampingFraction: 0.94), value: enableDuoGlanceMode)
                .animation(.spring(response: 0.34, dampingFraction: 0.94), value: enableClosedNotchLyrics)
                .animation(.spring(response: 0.34, dampingFraction: 0.94), value: showAudioChainBadge)
            }
            .frame(maxWidth: .infinity)
            .frame(height: stageHeight)
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { stageWidth = geo.size.width }
                        .onChange(of: geo.size.width) { _, newWidth in
                            if abs(newWidth - stageWidth) > 0.5 {
                                stageWidth = newWidth
                            }
                        }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
            )
            .animation(.spring(response: 0.36, dampingFraction: 0.88), value: mode)
            .animation(.spring(response: 0.32, dampingFraction: 0.88), value: inlineHUD)

            // Contextual interactive dock directly below the stage
            if allowEditing {
                contextualDock
            } else if mode == .hud && !showModePicker {
                HStack(spacing: 8) {
                    Text("Test HUD level")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "speaker.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(value: $previewHUDVolume, in: 0...1)
                        .frame(width: 140)
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onAppear {
            if musicControlSlots.count < MusicControlButton.maxSlotCount {
                musicControlSlots.append(
                    contentsOf: Array(repeating: .none, count: MusicControlButton.maxSlotCount - musicControlSlots.count)
                )
            }
        }
    }

    // MARK: - Stage Backdrop & Top Bar

    private var studioTopBar: some View {
        HStack(spacing: 8) {
            Picker("", selection: $mode) {
                ForEach(NotchStudioMode.allCases) { item in
                    Text(item.localizedTitle).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 224)

            Spacer()

            if allowEditing && mode == .open {
                Text("Drag items to reorder · Click × to hide")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        resetLayoutDefaults()
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(String(localized: "Reset layout to defaults"))
            } else if mode == .closed {
                HStack(spacing: 6) {
                    Button {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.94)) {
                            simulateDuoGlance.toggle()
                            if simulateDuoGlance {
                                simulateSneakPeek = false
                            }
                        }
                    } label: {
                        Label(
                            LocalizedStringKey("Duo Glance"),
                            systemImage: simulateDuoGlance ? "rectangle.split.2x1.fill" : "rectangle.split.2x1"
                        )
                        .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!enableDuoGlanceMode)

                    Button {
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                            simulateSneakPeek.toggle()
                            if simulateSneakPeek {
                                simulateDuoGlance = false
                            }
                        }
                    } label: {
                        Label(
                            simulateSneakPeek ? LocalizedStringKey("Hide Sneak Peek") : LocalizedStringKey("Test Sneak Peek"),
                            systemImage: "sparkles"
                        )
                        .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!enableSneakPeek)
                }
            } else if mode == .hud {
                HStack(spacing: 6) {
                    Image(systemName: "speaker.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(value: $previewHUDVolume, in: 0...1)
                        .frame(width: 110)
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var stageBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.13, blue: 0.25),
                    Color(red: 0.06, green: 0.09, blue: 0.17),
                    Color(red: 0.10, green: 0.08, blue: 0.20)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [
                    reactiveAccent.opacity(0.22),
                    Color.clear
                ],
                center: .top,
                startRadius: 10,
                endRadius: 300
            )
        }
    }

    private var menuBarBackdrop: some View {
        let barHeight: CGFloat = mode == .open ? max(22, 28 * openScale) : 26
        return HStack {
            HStack(spacing: 8) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 10, weight: .semibold))
                if mode != .open || stageWidth > 680 {
                    Text("Finder")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text("File")
                        .font(.system(size: 9.5, weight: .regular))
                        .opacity(0.65)
                    Text("Edit")
                        .font(.system(size: 9.5, weight: .regular))
                        .opacity(0.65)
                }
            }
            .foregroundStyle(.white.opacity(0.78))

            Spacer()

            HStack(spacing: 7) {
                if mode != .open || stageWidth > 680 {
                    Image(systemName: "wifi")
                    Image(systemName: "battery.100percent")
                }
                Text("09:41")
                    .monospacedDigit()
            }
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(.white.opacity(0.78))
        }
        .padding(.horizontal, 10)
        .frame(height: barHeight)
        .background(Color.black.opacity(0.28))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 0.5)
        }
    }

    // MARK: - Open Notch 1:1 Interactive Preview (Exact 640x190 Real Geometry)

    private var openNotchScaledPreview: some View {
        let scale = openScale
        return openNotchCanvas
            .frame(width: openNotchSize.width, height: openNotchSize.height, alignment: .top)
            .scaleEffect(scale, anchor: .top)
            .frame(
                width: openNotchSize.width * scale,
                height: openNotchSize.height * scale,
                alignment: .top
            )
    }

    private var openNotchCanvas: some View {
        let topRadius = cornerRadiusScaling ? cornerRadiusInsets.opened.top : cornerRadiusInsets.closed.top
        let bottomRadius = cornerRadiusScaling ? cornerRadiusInsets.opened.bottom : cornerRadiusInsets.closed.bottom
        let shape = NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius)
        let horizontalInset = (cornerRadiusScaling ? cornerRadiusInsets.opened.top : cornerRadiusInsets.opened.bottom) + 12

        let orderedTabs = NotchTabItem.normalizedOrder(notchTabsOrder).filter(\.isEnabled)
        let orderedTools = NotchHeaderTool.normalizedOrder(headerRightOrder).filter(\.isEnabled)

        return VStack(alignment: .leading, spacing: 6) {
            // Exact BoringHeader replica (height 32)
            HStack(spacing: 0) {
                // Left: Icon-only tabs matching TabSelectionView + TabButton
                HStack(spacing: 4) {
                    if coordinator.alwaysShowTabs || orderedTabs.count > 1 {
                        ForEach(orderedTabs) { tab in
                            interactiveTabChip(tab)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Center spacer matching vm.closedNotchSize.width (185 pt)
                Color.clear
                    .frame(width: 185)

                // Right: Real header tools matching BoringHeader
                HStack(spacing: 4) {
                    ForEach(orderedTools) { tool in
                        interactiveToolChip(tool)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: 32)

            // Main content area (height ~138 pt, matching NotchHomeView 1:1)
            Group {
                switch activePreviewTab {
                case .home:
                    openHomeContent
                case .shelf:
                    openShelfPreviewContent
                case .clipboard:
                    openClipsPreviewContent
                case .agents:
                    openAgentsPreviewContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, horizontalInset)
        .padding(.bottom, 12)
        .frame(width: openNotchSize.width, height: openNotchSize.height, alignment: .top)
        .background {
            NotchSurfaceBackground(
                surfaceStyle: notchSurfaceStyle,
                borderStyle: notchBorderStyle,
                customColorData: notchCustomColorData,
                tintIntensity: notchTintIntensity,
                albumColor: albumAccent,
                isOpen: true
            )
        }
        .overlay(alignment: .top) {
            // Authentic MacBook physical camera notch silhouette
            NotchShape(topCornerRadius: 6, bottomCornerRadius: 11)
                .fill(Color.black)
                .frame(width: 178, height: 32)
                .allowsHitTesting(false)
        }
        .clipShape(shape)
        .overlay {
            NotchBorderOverlay(
                shape: shape,
                borderStyle: notchBorderStyle,
                albumColor: albumAccent,
                isOpen: true
            )
        }
        .overlay(alignment: .top) {
            if notchSurfaceStyle != .customColor {
                Rectangle()
                    .fill(.black)
                    .frame(height: 1)
                    .padding(.horizontal, topRadius)
            }
        }
        .shadow(
            color: enableShadow ? .black.opacity(0.7) : .clear,
            radius: cornerRadiusScaling ? 6 : 4,
            y: 3
        )
        .preferredColorScheme(.dark)
    }

    // MARK: - 1:1 NotchHomeView Content (Music Player + Real Calendar)

    private var openHomeContent: some View {
        HStack(alignment: .top, spacing: 15) {
            // Music Player View (AlbumArt + MusicControls)
            HStack(spacing: 8) {
                // AlbumArtView replica (90x90 + ambient glow + 30x30 AppIcon badge)
                ZStack(alignment: .bottomTrailing) {
                    if lightingEffect {
                        previewArtworkImage
                            .frame(width: 90, height: 90)
                            .clipped()
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: cornerRadiusScaling
                                        ? MusicPlayerImageSizes.cornerRadiusInset.opened
                                        : MusicPlayerImageSizes.cornerRadiusInset.closed
                                )
                            )
                            .scaleEffect(x: 1.3, y: 1.4)
                            .rotationEffect(.degrees(92))
                            .blur(radius: 40)
                            .opacity(0.5)
                            .allowsHitTesting(false)
                    }

                    ZStack(alignment: .bottomTrailing) {
                        previewArtworkImage
                            .frame(width: 90, height: 90)
                            .clipped()
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: cornerRadiusScaling
                                        ? MusicPlayerImageSizes.cornerRadiusInset.opened
                                        : MusicPlayerImageSizes.cornerRadiusInset.closed
                                )
                            )

                        if !musicManager.usingAppIconForArtwork {
                            AppIcon(for: musicManager.bundleIdentifier ?? "com.apple.Music")
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 30, height: 30)
                                .offset(x: 10, y: 10)
                        }
                    }
                }
                .padding(.all, 5)

                // MusicControlsView replica
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(previewTitle)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(previewArtist)
                            .font(.headline)
                            .fontWeight(.medium)
                            .foregroundStyle(playerColorTinting ? albumAccent : .gray)
                            .lineLimit(1)
                        if enableLyrics {
                            Text(previewLyricLine)
                                .font(.subheadline)
                                .foregroundStyle(.gray)
                                .lineLimit(1)
                        }
                    }

                    // MusicSliderView replica with elapsed & duration timestamps
                    VStack(spacing: 3) {
                        let progress = previewDuration > 0 ? min(max(previewElapsed / previewDuration, 0), 1) : 0.42
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.gray.opacity(0.3))
                                    .frame(height: 5)
                                Capsule()
                                    .fill(resolvedSliderColor)
                                    .frame(width: geo.size.width * progress, height: 5)
                            }
                            .frame(height: 10, alignment: .center)
                        }
                        .frame(height: 10)

                        HStack(spacing: 4) {
                            Text(formatTime(previewElapsed))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize()
                            Spacer(minLength: 4)
                            if showAudioChainBadge {
                                AudioChainBadgeView(
                                    style: .compact,
                                    accentColor: playerColorTinting ? albumAccent : nil,
                                    previewSnapshot: AudioChainSnapshot(
                                        deviceName: "USB DAC",
                                        sampleRateHz: 96_000,
                                        bitDepth: 24,
                                        transportKind: .usb
                                    )
                                )
                            }
                            Spacer(minLength: 4)
                            Text(formatTime(previewDuration))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(playerColorTinting ? albumAccent : .gray)
                    }
                    .padding(.top, 3)

                    // 6 directly draggable HoverButton slots (borderless at rest like real notch)
                    let displayedSlots = Array(0..<MusicControlButton.maxSlotCount)
                    let activeCount = displayedSlots.filter { slot(at: $0) != .none || allowEditing }.count
                    HStack(spacing: activeCount > 5 ? 1 : 6) {
                        ForEach(displayedSlots, id: \.self) { index in
                            if slot(at: index) != .none || allowEditing {
                                interactiveMusicSlot(at: index)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)
                }
                .padding(.top, 4)
                .padding(.leading, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right column: Exact BoringCalendar replica (215 pt wide)
            if showCalendar {
                studioCalendarReplica
                    .frame(width: 215, height: 120, alignment: .top)
                    .transition(.opacity)
            }
        }
    }

    private var studioCalendarReplica: some View {
        let today = Date()
        let cal = Calendar.current
        let days: [Date] = (-2...2).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
        let realEvents = EventListView.filteredEvents(
            events: calendarManager.events,
            hideCompletedReminders: hideCompletedReminders,
            hideAllDayEvents: hideAllDayEvents
        )

        return VStack(spacing: 0) {
            // Exact CalendarView header: Month + Year | 5-day strip with alpha mask fade
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading) {
                    Text(today.formatted(.dateTime.month(.abbreviated)))
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                    Text(today.formatted(.dateTime.year()))
                        .font(.title3)
                        .fontWeight(.light)
                        .foregroundStyle(Color(white: 0.65))
                }
                .fixedSize(horizontal: true, vertical: false)

                HStack(spacing: 0) {
                    ForEach(days, id: \.self) { date in
                        let isToday = cal.isDateInToday(date)
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isToday ? reactiveAccentBackground : Color.clear)
                            VStack(spacing: 8) {
                                Text(Self.weekdayFormatter.string(from: date))
                                    .font(.caption)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .foregroundStyle(isToday ? .white : Color(white: 0.65))
                                ZStack {
                                    Circle()
                                        .fill(isToday ? reactiveAccent : Color.clear)
                                        .frame(width: 20, height: 20)
                                    Text("\(cal.component(.day, from: date))")
                                        .font(.body)
                                        .fontWeight(.medium)
                                        .monospacedDigit()
                                        .foregroundStyle(isToday ? .white : Color(white: 0.65))
                                }
                            }
                        }
                        .frame(width: 30, height: 48)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .frame(height: 50)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.14),
                            .init(color: .black, location: 0.86),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            }
            .frame(height: 50)

            // Event list matching EventListView 1:1
            VStack(spacing: 0) {
                if let first = realEvents.first {
                    ForEach(Array(realEvents.prefix(2).enumerated()), id: \.element.id) { idx, event in
                        if idx > 0 {
                            Rectangle()
                                .fill(Color.gray.opacity(0.2))
                                .frame(height: 0.5)
                        }
                        studioEventRow(
                            color: Color(event.calendar.color),
                            title: event.title,
                            location: event.location,
                            startText: event.isAllDay ? String(localized: "All-day") : event.start.formatted(date: .omitted, time: .shortened),
                            endText: event.isAllDay ? nil : event.end.formatted(date: .omitted, time: .shortened),
                            dimmed: event.eventStatus == .ended && cal.isDateInToday(event.start)
                        )
                        .padding(.vertical, 5)
                    }
                    let _ = first
                } else {
                    studioEventRow(
                        color: reactiveAccent,
                        title: "Design Review",
                        location: "Studio · Room 303",
                        startText: "19:00",
                        endText: "20:20",
                        dimmed: false
                    )
                    .padding(.vertical, 5)
                }
            }
            .padding(.top, 4)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
        }
    }

    private func studioEventRow(
        color: Color,
        title: String,
        location: String?,
        startText: String,
        endText: String?,
        dimmed: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Rectangle()
                .fill(color)
                .frame(width: 3)
                .cornerRadius(1.5)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(.white)
                    .lineLimit(showFullEventTitles ? 2 : 1)

                if let location, !location.isEmpty {
                    Text(location)
                        .font(.caption)
                        .foregroundStyle(Color(white: 0.65))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 4) {
                Text(startText)
                    .foregroundStyle(.white)
                if let endText {
                    Text(endText)
                        .foregroundStyle(Color(white: 0.65))
                }
            }
            .font(.caption)
            .monospacedDigit()
            .frame(minWidth: 44, alignment: .trailing)
            .fixedSize(horizontal: true, vertical: false)
        }
        .fixedSize(horizontal: false, vertical: true)
        .opacity(dimmed ? 0.6 : 1.0)
    }

    // MARK: - Secondary Tab Previews (Shelf, Clips, Agents)

    private var openShelfPreviewContent: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        LinearGradient(
                            colors: [Color.black.opacity(0.35), Color.black.opacity(0.20)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [9]))
                    )
                VStack(spacing: 6) {
                    Circle()
                        .fill(Color.white.opacity(0.09))
                        .frame(width: 46, height: 46)
                        .overlay(
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(.gray)
                        )
                    Text("AirDrop")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .frame(width: 124, height: 124)

            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [9]))
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(.gray)
                    Text("Drop files here")
                        .font(.system(.callout, design: .rounded).weight(.medium))
                        .foregroundStyle(.white.opacity(0.65))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 124)
        }
        .padding(.top, 4)
    }

    private var openClipsPreviewContent: some View {
        RoundedRectangle(cornerRadius: 16)
            .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 1.5))
            .overlay {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 10))
                                .foregroundStyle(.gray)
                            Text("Search clipboard…")
                                .font(.system(size: 11))
                                .foregroundStyle(.gray)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        Spacer()
                    }

                    HStack(spacing: 8) {
                        previewClipCard(icon: "text.alignleft", badge: "TEXT", body: "brew install --cask gravitynotch")
                        previewClipCard(icon: "link", badge: "URL", body: "github.com/adrielakak/GravityNotch")
                        previewClipCard(icon: "paintpalette", badge: "COLOR", body: "#1219ED")
                    }
                }
                .padding(10)
            }
            .frame(height: 126)
            .padding(.top, 2)
    }

    private func previewClipCard(icon: String, badge: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(reactiveAccent)
                Text(badge)
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.gray)
            }
            Text(body)
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
    }

    private var openAgentsPreviewContent: some View {
        RoundedRectangle(cornerRadius: 16)
            .stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 1.5))
            .overlay {
                HStack(spacing: 12) {
                    Circle()
                        .fill(reactiveAccent.opacity(0.18))
                        .frame(width: 40, height: 40)
                        .overlay(
                            Image(systemName: "sparkles")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(reactiveAccent)
                        )
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text("Antigravity")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Circle()
                                .fill(Color.green)
                                .frame(width: 6, height: 6)
                        }
                        Text("GravityNotch · Building Notch Live Studio")
                            .font(.system(size: 11))
                            .foregroundStyle(.gray)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 126)
            .padding(.top, 2)
    }

    @ViewBuilder
    private var previewArtworkImage: some View {
        if hasRealArtwork {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.16, green: 0.24, blue: 0.56),
                        Color(red: 0.42, green: 0.18, blue: 0.52)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.82))
            }
        }
    }

    private var resolvedSliderColor: Color {
        switch sliderColor {
        case .albumArt: return Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.8)
        case .accent: return reactiveAccent
        case .white: return .white
        }
    }

    // MARK: - Interactive Draggable Chips (1:1 Icon-Only Tabs, Real Tools, Borderless HoverButtons)

    private func interactiveTabChip(_ tab: NotchTabItem) -> some View {
        let isSelected = activePreviewTab == tab
        let isHovering = hoveredTab == tab

        return ZStack(alignment: .topTrailing) {
            Image(systemName: tab.icon)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isSelected ? .white : (isHovering ? .white.opacity(0.85) : .gray))
                .frame(width: 36, height: 26)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Color.white.opacity(0.15))
                    } else if isHovering && allowEditing {
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                    }
                }
                .overlay {
                    if isHovering && allowEditing {
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8)
                    }
                }
                .contentShape(Capsule())
                .onTapGesture {
                    withAnimation(.smooth(duration: 0.2)) {
                        activePreviewTab = tab
                    }
                }

            if allowEditing && tab.canBeHidden && isHovering {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        tab.isEnabled = false
                        if activePreviewTab == tab { activePreviewTab = .home }
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.95), Color.black.opacity(0.85))
                }
                .buttonStyle(.plain)
                .offset(x: 4, y: -4)
                .help(String(localized: "Hide tab"))
            }
        }
        .onHover { hoveredTab = $0 ? tab : (hoveredTab == tab ? nil : hoveredTab) }
        .help(LocalizedStringKey(tab.label))
        .if(allowEditing) { view in
            view
                .onDrag {
                    NSItemProvider(object: NSString(string: "tab:\(tab.rawValue)"))
                }
                .onDrop(of: [UTType.plainText.identifier], isTargeted: nil) { providers in
                    handleTabDrop(providers, onto: tab)
                }
        }
    }

    private func interactiveToolChip(_ tool: NotchHeaderTool) -> some View {
        let isHovering = hoveredTool == tool

        return ZStack(alignment: .topTrailing) {
            Group {
                switch tool {
                case .camera:
                    headerIconReplica(
                        "web.camera",
                        color: NotchButtonColorResolver.color(
                            for: .camera,
                            isActive: false,
                            mode: headerButtonColorMode,
                            customColors: headerToolCustomColors,
                            accentColor: reactiveAccent
                        )
                    )
                case .ocr:
                    headerIconReplica(
                        "text.viewfinder",
                        color: NotchButtonColorResolver.color(
                            for: .ocr,
                            isActive: false,
                            mode: headerButtonColorMode,
                            customColors: headerToolCustomColors,
                            accentColor: reactiveAccent
                        )
                    )
                case .caffeine:
                    headerIconReplica(
                        caffeine.isActive ? "cup.and.saucer.fill" : "cup.and.saucer",
                        color: NotchButtonColorResolver.color(
                            for: .caffeine,
                            isActive: caffeine.isActive,
                            mode: headerButtonColorMode,
                            customColors: headerToolCustomColors,
                            accentColor: reactiveAccent
                        )
                    )
                case .timer:
                    headerIconReplica(
                        notchTimer.isActive ? "timer.circle.fill" : "timer",
                        color: NotchButtonColorResolver.color(
                            for: .timer,
                            isActive: notchTimer.isActive,
                            mode: headerButtonColorMode,
                            customColors: headerToolCustomColors,
                            accentColor: reactiveAccent
                        )
                    )
                case .settings:
                    headerIconReplica(
                        "gear",
                        color: NotchButtonColorResolver.color(
                            for: .settings,
                            isActive: false,
                            mode: headerButtonColorMode,
                            customColors: headerToolCustomColors,
                            accentColor: reactiveAccent
                        )
                    )
                case .battery:
                    Group {
                        if showBatteryPercentage {
                            BatteryPercentageView(
                                levelBattery: batteryModel.levelBattery,
                                isPluggedIn: batteryModel.isPluggedIn,
                                isCharging: batteryModel.isCharging,
                                isInLowPowerMode: batteryModel.isInLowPowerMode,
                                batteryWidth: 28,
                                isForNotification: false
                            )
                        } else {
                            BatteryView(
                                levelBattery: batteryModel.levelBattery,
                                isPluggedIn: batteryModel.isPluggedIn,
                                isCharging: batteryModel.isCharging,
                                isInLowPowerMode: batteryModel.isInLowPowerMode,
                                batteryWidth: 28,
                                isForNotification: false
                            )
                        }
                    }
                    .frame(height: 26)
                    .padding(.leading, 6)
                    .padding(.trailing, 2)
                    .id("\(showBatteryPercentage)-\(showPowerStatusIcons)")
                }
            }
            .background {
                if isHovering && allowEditing {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8)
                        )
                }
            }
            .contentShape(Capsule())

            if allowEditing && isHovering {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        tool.isEnabled = false
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.95), Color.black.opacity(0.85))
                }
                .buttonStyle(.plain)
                .offset(x: 4, y: -4)
                .help(String(localized: "Hide tool"))
            }
        }
        .onHover { hoveredTool = $0 ? tool : (hoveredTool == tool ? nil : hoveredTool) }
        .help(tool.localizedTitle)
        .if(allowEditing) { view in
            view
                .onDrag {
                    NSItemProvider(object: NSString(string: "tool:\(tool.rawValue)"))
                }
                .onDrop(of: [UTType.plainText.identifier], isTargeted: nil) { providers in
                    handleToolDrop(providers, onto: tool)
                }
        }
    }

    private func headerIconReplica(_ systemName: String, color: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 28, height: 26)
    }

    private func slot(at index: Int) -> MusicControlButton {
        index < musicControlSlots.count ? musicControlSlots[index] : .none
    }

    private func slotIconName(for slot: MusicControlButton) -> String {
        switch slot {
        case .playPause:
            return musicManager.isPlaying ? "pause.fill" : "play.fill"
        case .repeatMode:
            return musicManager.repeatMode == .one ? "repeat.1" : "repeat"
        case .favorite:
            return musicManager.isFavoriteTrack ? "heart.fill" : "heart"
        default:
            return slot.iconName
        }
    }

    private func slotIconColor(for slot: MusicControlButton) -> Color {
        switch slot {
        case .shuffle:
            return musicManager.isShuffled ? .red : .white
        case .repeatMode:
            return musicManager.repeatMode == .off ? .white : .red
        case .favorite:
            return musicManager.isFavoriteTrack ? .red : .white
        case .audioOutput:
            return audioRouting.showPanelInHome ? reactiveAccent : .white
        case .playingNext:
            return playingNext.showQueueInHome ? reactiveAccent : .white
        default:
            return .white
        }
    }

    private func interactiveMusicSlot(at index: Int) -> some View {
        let current = slot(at: index)
        let isHovering = hoveredSlotIndex == index
        let size: CGFloat = current.prefersLargeScale ? 40 : 30

        return ZStack(alignment: .topTrailing) {
            ZStack {
                if current == .none {
                    Capsule()
                        .fill(Color.white.opacity(isHovering ? 0.10 : 0.03))
                        .overlay(
                            Capsule()
                                .strokeBorder(style: StrokeStyle(lineWidth: 0.9, dash: [3, 3]))
                                .foregroundStyle(Color.white.opacity(isHovering ? 0.45 : 0.22))
                        )
                        .frame(width: 28, height: 26)
                } else {
                    Capsule()
                        .fill(isHovering ? Color.gray.opacity(0.24) : Color.clear)
                        .overlay {
                            if isHovering && allowEditing {
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.26), lineWidth: 0.8)
                            }
                        }
                        .frame(width: size, height: size)
                        .overlay {
                            Image(systemName: slotIconName(for: current))
                                .foregroundStyle(slotIconColor(for: current))
                                .font(current.prefersLargeScale ? .largeTitle : .body)
                        }
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
            .onTapGesture {
                if allowEditing {
                    withAnimation(.easeOut(duration: 0.16)) {
                        showControlsPalette = true
                    }
                }
            }

            if allowEditing && current != .none && isHovering {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        setMusicSlot(.none, at: index)
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.95), Color.black.opacity(0.85))
                }
                .buttonStyle(.plain)
                .offset(x: 3, y: -3)
                .help(String(localized: "Clear slot"))
            }
        }
        .onHover { hoveredSlotIndex = $0 ? index : (hoveredSlotIndex == index ? nil : hoveredSlotIndex) }
        .help(current.label)
        .if(allowEditing) { view in
            view
                .onDrag {
                    NSItemProvider(object: NSString(string: "slot:\(index)"))
                }
                .onDrop(of: [UTType.plainText.identifier], isTargeted: nil) { providers in
                    handleMusicSlotDrop(providers, toIndex: index)
                }
        }
    }

    // MARK: - Closed Notch Live Preview

    private var closedNotchPreview: some View {
        let shape = NotchShape(topCornerRadius: 6, bottomCornerRadius: 14)
        let showInlinePeek = simulateSneakPeek && enableSneakPeek && sneakPeekStyles == .inline
        let showStandardPeek = simulateSneakPeek && enableSneakPeek && sneakPeekStyles == .standard
        let spectrumTint: Color = coloredSpectrogram ? albumAccent : Color(white: 0.78)
        let previewDecision = NotchPriorityArbiter.resolve(
            NotchClosedInput(
                isMusicActive: true,
                closedLyricsEligible: enableLyrics && enableClosedNotchLyrics && !showInlinePeek && !showStandardPeek,
                isAgentActive: simulateDuoGlance && enableAgentLiveActivity,
                isTimerRunning: simulateDuoGlance,
                duoGlanceEnabled: enableDuoGlanceMode
            )
        )
        let showsLyricsPreview = !showInlinePeek && previewDecision.showsClosedLyricsTicker
        let showsDuoAgentPreview = !showInlinePeek && previewDecision.tier == .t2DuoGlance && previewDecision.rightWing == .agentStatus
        let showsDuoTimerPreview = !showInlinePeek && previewDecision.tier == .t2DuoGlance && previewDecision.rightWing == .timerCountdown
        let previewWidth: CGFloat = {
            if showInlinePeek { return 376 }
            if showsDuoTimerPreview { return 266 }
            return 226
        }()

        return VStack(spacing: 4) {
            HStack(spacing: 10) {
                previewArtworkImage
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if showFocusLiveActivity {
                            Image(systemName: "moon.fill")
                                .font(.system(size: 6.5, weight: .bold))
                                .foregroundStyle(Color(red: 0.55, green: 0.50, blue: 1.0))
                                .frame(width: 10, height: 10)
                                .background(Circle().fill(Color.black.opacity(0.9)))
                                .offset(x: 2, y: 2)
                        }
                    }

                if showInlinePeek {
                    Text(previewTitle)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(coloredSpectrogram ? albumAccent : .white.opacity(0.85))
                        .lineLimit(1)
                        .frame(maxWidth: 84, alignment: .leading)
                }

                // Simulated camera area
                Spacer(minLength: showInlinePeek ? 86 : 126)

                if showInlinePeek {
                    Text(previewArtist)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(coloredSpectrogram ? albumAccent.opacity(0.8) : .gray)
                        .lineLimit(1)
                        .frame(maxWidth: 74, alignment: .trailing)
                }

                if showsDuoAgentPreview {
                    DuoGlanceAgentWingView(
                        role: .status,
                        kind: .claudeCode,
                        phase: .editing,
                        isWorking: false,
                        isActive: true,
                        contextPercentage: 62,
                        isLowPowerMode: true,
                        isHovered: false,
                        closedHeight: 32
                    )
                } else if showsDuoTimerPreview {
                    DuoGlanceTimerWingView(
                        remainingText: "14:20",
                        progress: 0.72,
                        closedHeight: 32
                    )
                } else {
                    AudioSpectrumView(
                        isPlaying: $previewPlaying,
                        color: spectrumTint,
                        allowSimulatedPreview: !musicManager.isPlaying
                    )
                    .frame(width: 17, height: 12)
                    .overlay(alignment: .bottomTrailing) {
                        if enableAgentLiveActivity {
                            Circle()
                                .fill(Color(red: 0.36, green: 0.86, blue: 0.56))
                                .frame(width: 4.5, height: 4.5)
                                .offset(x: 2, y: 2)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)

            ClosedNotchLyricsPreviewView(
                maxWidth: 210,
                closedHeight: 22,
                accentColor: albumAccent
            )
            .frame(maxWidth: 210, alignment: .center)
            .padding(.horizontal, 8)
            .padding(.bottom, 5)
            .frame(height: 27, alignment: .bottom)
            .opacity(showsLyricsPreview ? 1 : 0)
            .scaleEffect(showsLyricsPreview ? 1 : 0.96, anchor: .top)
            .frame(height: showsLyricsPreview ? 27 : 0, alignment: .bottom)
            .clipped()
            .allowsHitTesting(false)

            if showStandardPeek {
                HStack(spacing: 5) {
                    Image(systemName: "music.note")
                        .font(.system(size: 9.5))
                    Text("\(previewTitle) — \(previewArtist)")
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(playerColorTinting ? albumAccent : .gray)
                .padding(.horizontal, 14)
                .padding(.bottom, 7)
                .transition(.opacity)
            }
        }
        .frame(width: previewWidth)
        .animation(.spring(response: 0.36, dampingFraction: 0.96), value: showsLyricsPreview)
        .background {
            NotchSurfaceBackground(
                surfaceStyle: notchSurfaceStyle,
                borderStyle: notchBorderStyle,
                customColorData: notchCustomColorData,
                tintIntensity: notchTintIntensity,
                albumColor: albumAccent,
                isOpen: false
            )
        }
        .clipShape(shape)
        .overlay {
            NotchBorderOverlay(
                shape: shape,
                borderStyle: notchBorderStyle,
                albumColor: albumAccent,
                isOpen: false
            )
        }
        .shadow(color: enableShadow ? .black.opacity(0.55) : .clear, radius: 6, y: 2)
        .preferredColorScheme(.dark)
    }

    // MARK: - HUD Live Preview (Exact DraggableProgressBar Rendering)

    private var hudBarFill: AnyShapeStyle {
        if enableGradient {
            return AnyShapeStyle(
                LinearGradient(
                    colors: systemEventIndicatorUseAccent
                        ? [reactiveAccent, reactiveAccent.ensureMinimumBrightness(factor: 0.2)]
                        : [Color.white, Color.white.opacity(0.2)],
                    startPoint: .trailing,
                    endPoint: .leading
                )
            )
        }
        return AnyShapeStyle(systemEventIndicatorUseAccent ? reactiveAccent : Color.white)
    }

    private var hudShadowColor: Color {
        guard systemEventIndicatorShadow else { return .clear }
        return systemEventIndicatorUseAccent
            ? reactiveAccent.ensureMinimumBrightness(factor: 0.7)
            : Color.white
    }

    private var hudSpeakerSymbol: String {
        switch previewHUDVolume {
        case 0: return "speaker.slash.fill"
        case 0...0.3: return "speaker.wave.1.fill"
        case 0.3...0.8: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    private var hudNotchPreview: some View {
        let shape = NotchShape(topCornerRadius: 6, bottomCornerRadius: 14)

        return Group {
            if inlineHUD {
                HStack(spacing: 10) {
                    HStack(spacing: 5) {
                        Image(systemName: hudSpeakerSymbol)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 18, alignment: .leading)
                        Text("Volume")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .frame(width: 84, alignment: .leading)

                    Spacer(minLength: 96)

                    HStack(spacing: 6) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.tertiary)
                                Capsule()
                                    .fill(hudBarFill)
                                    .frame(width: max(0, min(geo.size.width * previewHUDVolume, geo.size.width)))
                                    .shadow(color: hudShadowColor, radius: 8, x: 3)
                                    .opacity(previewHUDVolume.isZero ? 0 : 1)
                            }
                        }
                        .frame(width: 68, height: 5)

                        if showClosedNotchHUDPercentage {
                            Text("\(Int(previewHUDVolume * 100))%")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.gray)
                                .frame(width: 32, alignment: .trailing)
                        }
                    }
                    .frame(width: showClosedNotchHUDPercentage ? 106 : 74, alignment: .trailing)
                }
                .padding(.horizontal, 12)
                .frame(width: showClosedNotchHUDPercentage ? 344 : 312, height: 34)
            } else {
                VStack(spacing: 8) {
                    Spacer().frame(height: 24)
                    HStack(spacing: 12) {
                        Image(systemName: hudSpeakerSymbol)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 20, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.tertiary)
                                Capsule()
                                    .fill(hudBarFill)
                                    .frame(width: max(0, min(geo.size.width * previewHUDVolume, geo.size.width)))
                                    .shadow(color: hudShadowColor, radius: 8, x: 3)
                                    .opacity(previewHUDVolume.isZero ? 0 : 1)
                            }
                        }
                        .frame(height: 6)
                        if showClosedNotchHUDPercentage {
                            Text("\(Int(previewHUDVolume * 100))%")
                                .font(.system(size: 12, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .frame(width: 35, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
                }
                .frame(width: 256)
            }
        }
        .background {
            NotchSurfaceBackground(
                surfaceStyle: notchSurfaceStyle,
                borderStyle: notchBorderStyle,
                customColorData: notchCustomColorData,
                tintIntensity: notchTintIntensity,
                albumColor: albumAccent,
                isOpen: false
            )
        }
        .clipShape(shape)
        .overlay {
            NotchBorderOverlay(
                shape: shape,
                borderStyle: notchBorderStyle,
                albumColor: albumAccent,
                isOpen: false
            )
        }
        .shadow(color: enableShadow ? .black.opacity(0.55) : .clear, radius: 6, y: 2)
        .preferredColorScheme(.dark)
    }

    // MARK: - Contextual Editing Dock (Hidden Items + Music Control Palette)

    @ViewBuilder
    private var contextualDock: some View {
        if mode == .open {
            let hiddenTabs = NotchTabItem.normalizedOrder(notchTabsOrder).filter { !$0.isEnabled }
            let hiddenTools = NotchHeaderTool.normalizedOrder(headerRightOrder).filter { !$0.isEnabled }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    if !hiddenTabs.isEmpty || !hiddenTools.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                Text("Add:")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                ForEach(hiddenTabs) { tab in
                                    Button {
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                            tab.isEnabled = true
                                        }
                                    } label: {
                                        Label(LocalizedStringKey(tab.label), systemImage: tab.icon)
                                            .font(.caption)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                ForEach(hiddenTools) { tool in
                                    Button {
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                            tool.isEnabled = true
                                        }
                                    } label: {
                                        Label(tool.localizedTitle, systemImage: tool.icon)
                                            .font(.caption)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                        }
                    } else {
                        Text("All tabs & header tools are visible. Drag directly on the notch above.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 6)

                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                            showControlsPalette.toggle()
                            if showControlsPalette {
                                activePreviewTab = .home
                            }
                        }
                    } label: {
                        Label(
                            LocalizedStringKey("Player Buttons"),
                            systemImage: showControlsPalette ? "chevron.up" : "slider.horizontal.below.rectangle"
                        )
                        .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if showControlsPalette {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Drag any button onto one of the 6 player slots in the notch above (or click to fill an empty slot):")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(MusicControlButton.pickerOptions, id: \.self) { control in
                                    VStack(spacing: 4) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(Color(NSColor.controlBackgroundColor))
                                                .frame(width: 36, height: 32)
                                            Image(systemName: control.iconName)
                                                .font(.system(size: control.prefersLargeScale ? 15 : 13, weight: .medium))
                                                .foregroundStyle(.primary)
                                        }
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7)
                                        )
                                        .onDrag {
                                            NSItemProvider(object: NSString(string: "control:\(control.rawValue)"))
                                        }
                                        .onTapGesture {
                                            withAnimation(.easeOut(duration: 0.16)) {
                                                activePreviewTab = .home
                                                if let emptyIdx = musicControlSlots.firstIndex(of: .none) {
                                                    setMusicSlot(control, at: emptyIdx)
                                                } else {
                                                    setMusicSlot(control, at: 0)
                                                }
                                            }
                                        }

                                        Text(control.label)
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .frame(width: 56)
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(NSColor.controlBackgroundColor).opacity(0.55))
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    // MARK: - Helpers & Drag/Drop Handlers

    private func formatTime(_ seconds: Double) -> String {
        let clamped = seconds.isFinite ? max(0, seconds) : 0
        let totalSeconds = Int(clamped)
        let totalMinutes = totalSeconds / 60
        let remainingSeconds = totalSeconds % 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
        }
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }

    private func handleTabDrop(_ providers: [NSItemProvider], onto target: NotchTabItem) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let raw = object as? String, raw.hasPrefix("tab:"),
                  let source = NotchTabItem(rawValue: String(raw.dropFirst(4))),
                  source != target else { return }
            DispatchQueue.main.async {
                var order = NotchTabItem.normalizedOrder(notchTabsOrder)
                guard let fromIdx = order.firstIndex(of: source),
                      let toIdx = order.firstIndex(of: target) else { return }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    let moved = order.remove(at: fromIdx)
                    order.insert(moved, at: toIdx)
                    notchTabsOrder = order
                }
            }
        }
        return true
    }

    private func handleToolDrop(_ providers: [NSItemProvider], onto target: NotchHeaderTool) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let raw = object as? String, raw.hasPrefix("tool:"),
                  let source = NotchHeaderTool(rawValue: String(raw.dropFirst(5))),
                  source != target else { return }
            DispatchQueue.main.async {
                var order = NotchHeaderTool.normalizedOrder(headerRightOrder)
                guard let fromIdx = order.firstIndex(of: source),
                      let toIdx = order.firstIndex(of: target) else { return }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    let moved = order.remove(at: fromIdx)
                    order.insert(moved, at: toIdx)
                    headerRightOrder = order
                }
            }
        }
        return true
    }

    private func handleMusicSlotDrop(_ providers: [NSItemProvider], toIndex: Int) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let raw = object as? String else { return }
            DispatchQueue.main.async {
                var slots = musicControlSlots
                if slots.count < MusicControlButton.maxSlotCount {
                    slots.append(contentsOf: Array(repeating: .none, count: MusicControlButton.maxSlotCount - slots.count))
                }
                if raw.hasPrefix("slot:"), let fromIdx = Int(raw.dropFirst(5)),
                   fromIdx >= 0, fromIdx < slots.count, toIndex >= 0, toIndex < slots.count, fromIdx != toIndex {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        slots.swapAt(fromIdx, toIndex)
                        musicControlSlots = slots
                    }
                } else if raw.hasPrefix("control:"),
                          let control = MusicControlButton(rawValue: String(raw.dropFirst(8))),
                          toIndex >= 0, toIndex < slots.count {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        slots[toIndex] = control
                        musicControlSlots = slots
                    }
                }
            }
        }
        return true
    }

    private func setMusicSlot(_ control: MusicControlButton, at index: Int) {
        var slots = musicControlSlots
        if slots.count < MusicControlButton.maxSlotCount {
            slots.append(contentsOf: Array(repeating: .none, count: MusicControlButton.maxSlotCount - slots.count))
        }
        guard index >= 0, index < slots.count else { return }
        slots[index] = control
        musicControlSlots = slots
    }

    private func resetLayoutDefaults() {
        notchTabsOrder = NotchTabItem.defaultOrder
        headerRightOrder = NotchHeaderTool.defaultOrder
        musicControlSlots = MusicControlButton.defaultLayout
        boringShelf = true
        showClipboardTab = true
        showAgentsTab = true
        showOCRButton = true
        showCaffeineButton = true
        showTimerButton = true
        settingsIconInNotch = true
        showBatteryIndicator = false
    }
}

private extension View {
    @ViewBuilder
    func `if`<Content: View>(_ condition: Bool, transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }
}
