//
//  NotchHomeView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-18.
//  Modified by Harsh Vardhan Goswami & Richard Kunkli & Mustafa Ramadan
//

import Combine
import Defaults
import SwiftUI

// MARK: - Music Player Components

struct MusicPlayerView: View {
    @EnvironmentObject var vm: BoringViewModel
    let albumArtNamespace: Namespace.ID
    var isCompact: Bool = false

    var body: some View {
        HStack(spacing: isCompact ? 4 : 8) {
            AlbumArtView(vm: vm, albumArtNamespace: albumArtNamespace)
                .padding(.all, isCompact ? 3 : 5)
            MusicControlsView(isCompact: isCompact)
        }
    }
}

struct AlbumArtView: View {
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var vm: BoringViewModel
    let albumArtNamespace: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if Defaults[.lightingEffect] {
                albumArtBackground
            }
            albumArtButton
        }
    }

    private var albumArtBackground: some View {
        Image(nsImage: musicManager.albumArt)
            .resizable()
            .overlay {
                if let outgoing = musicManager.outgoingAutoMixArt, musicManager.outgoingAutoMixArtOpacity > 0.005 {
                    Image(nsImage: outgoing)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .opacity(musicManager.outgoingAutoMixArtOpacity)
                        .allowsHitTesting(false)
                }
            }
            .clipped()
            .clipShape(
                RoundedRectangle(
                    cornerRadius: Defaults[.cornerRadiusScaling]
                        ? MusicPlayerImageSizes.cornerRadiusInset.opened
                        : MusicPlayerImageSizes.cornerRadiusInset.closed)
            )
            .aspectRatio(1, contentMode: .fit)
            .scaleEffect(x: 1.3, y: 1.4)
            .rotationEffect(.degrees(92))
            .blur(radius: 40)
            .opacity(musicManager.isPlaying ? 0.5 : 0)
    }

    private var albumArtButton: some View {
        let artworkScale: CGFloat = reduceMotion ? 1.0 : (musicManager.isPlaying ? 1 : 0.85)
        let stateAnimation: Animation = reduceMotion
            ? .easeInOut(duration: 0.15)
            : .spring(response: 0.34, dampingFraction: 0.94)

        return ZStack {
            Button {
                musicManager.openMusicApp()
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    albumArtImage
                    appIconOverlay
                }
            }
            .buttonStyle(PlainButtonStyle())
            .scaleEffect(artworkScale)
            
            albumArtDarkOverlay
        }
        .animation(stateAnimation, value: musicManager.isPlaying)
    }

    private var albumArtDarkOverlay: some View {
        RoundedRectangle(
            cornerRadius: Defaults[.cornerRadiusScaling]
                ? MusicPlayerImageSizes.cornerRadiusInset.opened
                : MusicPlayerImageSizes.cornerRadiusInset.closed
        )
        .fill(Color.black.opacity(musicManager.isPlaying ? 0 : 0.45))
        .aspectRatio(1, contentMode: .fit)
        .scaleEffect(reduceMotion ? 1.0 : (musicManager.isPlaying ? 1 : 0.85))
        .allowsHitTesting(false)
    }
                

    private var albumArtImage: some View {
        Image(nsImage: musicManager.albumArt)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let outgoing = musicManager.outgoingAutoMixArt, musicManager.outgoingAutoMixArtOpacity > 0.005 {
                    Image(nsImage: outgoing)
                        .resizable()
                        .aspectRatio(1, contentMode: .fill)
                        .opacity(musicManager.outgoingAutoMixArtOpacity)
                        .allowsHitTesting(false)
                }
            }
            .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
            .clipped()
            .clipShape(
                RoundedRectangle(
                    cornerRadius: Defaults[.cornerRadiusScaling]
                        ? MusicPlayerImageSizes.cornerRadiusInset.opened
                        : MusicPlayerImageSizes.cornerRadiusInset.closed)
            )
    }

    @ViewBuilder
    private var appIconOverlay: some View {
        if vm.notchState == .open && !musicManager.usingAppIconForArtwork {
            AppIcon(for: musicManager.bundleIdentifier ?? "com.apple.Music")
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 30, height: 30)
                .offset(x: 10, y: 10)
                .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                .zIndex(2)
        }
    }
}

struct MusicControlsView: View {
    var isCompact: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var playingNext = PlayingNextManager.shared
    @ObservedObject var audioRouting = AudioOutputRoutingMenu.shared
        @EnvironmentObject var vm: BoringViewModel
        @ObservedObject var webcamManager = WebcamManager.shared
    @State private var sliderValue: Double = 0
    @State private var dragging: Bool = false
    @State private var lastDragged: Date = .distantPast
    @Default(.musicControlSlots) private var slotConfig
    @Default(.musicControlSlotLimit) private var slotLimit
    @Default(.enableLyrics) private var enableLyrics
    @Default(.playerColorTinting) private var playerColorTinting
    @Default(.showCalendar) private var showCalendar
    @Default(.showMirror) private var showMirror
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    var body: some View {
        VStack(alignment: .leading) {
            songInfoAndSlider
            slotToolbar
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var songInfoAndSlider: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 4) {
                songInfo(width: geo.size.width)
                musicSlider
            }
        }
        .padding(.top, 10)
        .padding(.leading, 5)
    }

    private func songInfo(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MarqueeText(
                $musicManager.songTitle, font: .headline, nsFont: .headline, textColor: .white,
                frameWidth: width)
            MarqueeText(
                $musicManager.artistName,
                font: .headline,
                nsFont: .headline,
                textColor: playerColorTinting
                    ? Color(nsColor: musicManager.avgColor)
                        .ensureMinimumBrightness(factor: 0.6) : .gray,
                frameWidth: width
            )
            .fontWeight(.medium)
            if enableLyrics {
                TimelineView(.animation(minimumInterval: 0.25, paused: !musicManager.isPlaying || musicManager.syncedLyrics.isEmpty)) { timeline in
                    let currentElapsed: Double = {
                        guard musicManager.isPlaying else { return musicManager.elapsedTime }
                        let delta = timeline.date.timeIntervalSince(musicManager.timestampDate)
                        let progressed = musicManager.elapsedTime + (delta * musicManager.playbackRate)
                        return min(max(progressed, 0), musicManager.songDuration)
                    }()
                    let line: String = {
                        if musicManager.isFetchingLyrics { return String(localized: "Loading lyrics…") }
                        if !musicManager.syncedLyrics.isEmpty {
                            return musicManager.lyricLine(at: currentElapsed)
                        }
                        let trimmed = musicManager.currentLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
                        return trimmed.isEmpty ? String(localized: "No lyrics found") : trimmed.replacingOccurrences(of: "\n", with: " ")
                    }()
                    let isPersian = line.unicodeScalars.contains { scalar in
                        let v = scalar.value
                        return v >= 0x0600 && v <= 0x06FF
                    }
                    MarqueeText(
                        .constant(line),
                        font: .subheadline,
                        nsFont: .subheadline,
                        textColor: musicManager.isFetchingLyrics ? .gray.opacity(0.7) : .gray,
                        frameWidth: width
                    )
                    .font(isPersian ? .custom("Vazirmatn-Regular", size: NSFont.preferredFont(forTextStyle: .subheadline).pointSize) : .subheadline)
                    .lineLimit(1)
                    .opacity(musicManager.isPlaying ? 1 : 0)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private var musicSlider: some View {
        TimelineView(.animation(minimumInterval: musicManager.playbackRate > 0 ? 0.1 : nil, paused: !musicManager.isPlaying)) { timeline in
            MusicSliderView(
                sliderValue: $sliderValue,
                duration: $musicManager.songDuration,
                lastDragged: $lastDragged,
                color: musicManager.avgColor,
                dragging: $dragging,
                currentDate: timeline.date,
                timestampDate: musicManager.timestampDate,
                elapsedTime: musicManager.elapsedTime,
                playbackRate: musicManager.playbackRate,
                isPlaying: musicManager.isPlaying
            ) { newValue in
                MusicManager.shared.seek(to: newValue)
            }
            .padding(.top, 5)
            .frame(height: 36)
        }
    }

    private var isCompactControls: Bool {
        let hasRightPane = audioRouting.showPanelInHome || playingNext.showQueueInHome || showCalendar
        let cameraVisible = showMirror && webcamManager.cameraAvailable && vm.isCameraExpanded
        return isCompact || (hasRightPane && cameraVisible)
    }

    private var slotToolbar: some View {
        let slots = activeSlots
        let compact = isCompactControls
        // Keep all configured slots accessible even when a right pane and camera are both open
        let buttonSpacing: CGFloat = compact ? 1 : (slots.count > 5 ? 1 : 6)
        return HStack(spacing: buttonSpacing) {
            ForEach(Array(slots.enumerated()), id: \.offset) { _, slot in
                slotView(for: slot, compact: compact)
                    .frame(alignment: .center)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var activeSlots: [MusicControlButton] {
        let sanitizedLimit = min(
            max(slotLimit, MusicControlButton.minSlotCount),
            MusicControlButton.maxSlotCount
        )
        let padded = slotConfig.padded(to: sanitizedLimit, filler: .none)
        return Array(padded.prefix(sanitizedLimit))
    }

    @ViewBuilder
    private func slotView(for slot: MusicControlButton, compact: Bool) -> some View {
        switch slot {
        case .shuffle:
            HoverButton(icon: "shuffle", iconColor: musicManager.isShuffled ? .red : .primary, scale: .medium, compact: compact) {
                MusicManager.shared.toggleShuffle()
            }
        case .previous:
            HoverButton(icon: "backward.fill", scale: .medium, compact: compact) {
                MusicManager.shared.previousTrack()
            }
        case .playPause:
            HoverButton(icon: musicManager.isPlaying ? "pause.fill" : "play.fill", scale: .large, compact: compact) {
                MusicManager.shared.togglePlay()
            }
        case .next:
            HoverButton(icon: "forward.fill", scale: .medium, compact: compact) {
                MusicManager.shared.nextTrack()
            }
        case .repeatMode:
            HoverButton(icon: repeatIcon, iconColor: repeatIconColor, scale: .medium, compact: compact) {
                MusicManager.shared.toggleRepeat()
            }
        case .volume:
            VolumeControlView(compact: compact)
        case .favorite:
            FavoriteControlButton(compact: compact)
        case .audioOutput:
            HoverButton(icon: "airplayaudio", iconColor: audioRouting.showPanelInHome ? reactiveAccent : .primary, scale: .medium, compact: compact) {
                audioRouting.togglePanel()
            }
        case .playingNext:
            HoverButton(icon: "music.note.list", iconColor: playingNext.showQueueInHome ? reactiveAccent : .primary, scale: .medium, compact: compact) {
                playingNext.toggleQueueView()
            }
        case .goBackward:
            HoverButton(icon: "gobackward.15", scale: .medium, compact: compact) {
                MusicManager.shared.skip(seconds: -15)
            }
        case .goForward:
            HoverButton(icon: "goforward.15", scale: .medium, compact: compact) {
                MusicManager.shared.skip(seconds: 15)
            }
        case .none:
            EmptyView()
        }
    }

    private var repeatIcon: String {
        switch musicManager.repeatMode {
        case .off:
            return "repeat"
        case .all:
            return "repeat"
        case .one:
            return "repeat.1"
        }
    }

    private var repeatIconColor: Color {
        switch musicManager.repeatMode {
        case .off:
            return .primary
        case .all, .one:
            return .red
        }
    }
}

struct FavoriteControlButton: View {
    var compact: Bool = false
    @ObservedObject var musicManager = MusicManager.shared

    var body: some View {
        HoverButton(icon: iconName, iconColor: iconColor, scale: .medium, compact: compact) {
            MusicManager.shared.toggleFavoriteTrack()
        }
        .disabled(!musicManager.canFavoriteTrack)
        .opacity(musicManager.canFavoriteTrack ? 1 : 0.35)
    }

    private var iconName: String {
        musicManager.isFavoriteTrack ? "heart.fill" : "heart"
    }

    private var iconColor: Color {
        musicManager.isFavoriteTrack ? .red : .primary
    }
}

private extension Array where Element == MusicControlButton {
    func padded(to length: Int, filler: MusicControlButton) -> [MusicControlButton] {
        if count >= length { return self }
        return self + Array(repeating: filler, count: length - count)
    }
}

// MARK: - Volume Control View

struct VolumeControlView: View {
    var compact: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var musicManager = MusicManager.shared
    @State private var volumeSliderValue: Double = 0.5
    @State private var dragging: Bool = false
    @State private var showVolumeSlider: Bool = false
    @State private var lastVolumeUpdateTime: Date = Date.distantPast
    private let volumeUpdateThrottle: TimeInterval = 0.1
    
    var body: some View {
        HStack(spacing: compact ? 3 : 4) {
            Button(action: {
                if musicManager.volumeControlSupported {
                    withAnimation(reduceMotion ? .easeInOut(duration: 0.12) : .spring(response: 0.28, dampingFraction: 0.95)) {
                        showVolumeSlider.toggle()
                    }
                }
            }) {
                Image(systemName: volumeIcon)
                    .font(.system(size: compact ? 13 : 14, weight: .medium))
                    .foregroundColor(musicManager.volumeControlSupported ? .white : .gray)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(!musicManager.volumeControlSupported)
            .frame(width: compact ? 22 : 24)

            if showVolumeSlider && musicManager.volumeControlSupported {
                CustomSlider(
                    value: $volumeSliderValue,
                    range: 0.0...1.0,
                    color: .white,
                    dragging: $dragging,
                    lastDragged: .constant(Date.distantPast),
                    onValueChange: { newValue in
                        MusicManager.shared.setVolume(to: newValue)
                    },
                    onDragChange: { newValue in
                        let now = Date()
                        if now.timeIntervalSince(lastVolumeUpdateTime) > volumeUpdateThrottle {
                            MusicManager.shared.setVolume(to: newValue)
                            lastVolumeUpdateTime = now
                        }
                    }
                )
                .frame(width: compact ? 38 : 48, height: 8)
                .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
            }
        }
        .clipped()
        .onReceive(musicManager.$volume) { volume in
            if !dragging {
                volumeSliderValue = volume
            }
        }
        .onReceive(musicManager.$volumeControlSupported) { supported in
            if !supported {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showVolumeSlider = false
                }
            }
        }
        .onChange(of: showVolumeSlider) { _, isShowing in
            if isShowing {
                // Sync volume from app when slider appears
                Task {
                    await MusicManager.shared.syncVolumeFromActiveApp()
                }
            }
        }
        .onDisappear {
            // volumeUpdateTask?.cancel() // No longer needed
        }
    }
    
    
    private var volumeIcon: String {
        if !musicManager.volumeControlSupported {
            return "speaker.slash"
        } else if volumeSliderValue == 0 {
            return "speaker.slash.fill"
        } else if volumeSliderValue < 0.33 {
            return "speaker.1.fill"
        } else if volumeSliderValue < 0.66 {
            return "speaker.2.fill"
        } else {
            return "speaker.3.fill"
        }
    }
}

// MARK: - Main View

struct NotchHomeView: View {
    @EnvironmentObject var vm: BoringViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var webcamManager = WebcamManager.shared
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var playingNext = PlayingNextManager.shared
    @ObservedObject var audioRouting = AudioOutputRoutingMenu.shared
    @Default(.showMirror) private var showMirror
    @Default(.showCalendar) private var showCalendar
    let albumArtNamespace: Namespace.ID

    var body: some View {
        Group {
            if !coordinator.firstLaunch {
                mainContent
            }
        }
        // simplified: use a straightforward opacity transition
        .transition(.opacity)
    }

    private var shouldShowCamera: Bool {
        showMirror && webcamManager.cameraAvailable && vm.isCameraExpanded
    }

    private var hasRightPane: Bool {
        audioRouting.showPanelInHome || playingNext.showQueueInHome || showCalendar
    }

    private var isTriplePane: Bool {
        shouldShowCamera && hasRightPane
    }

    private var mainContent: some View {
        let rightPaneWidth: CGFloat = shouldShowCamera ? 160 : 215
        let cameraAnimation: Animation = reduceMotion
            ? .easeInOut(duration: 0.16)
            : .spring(response: 0.34, dampingFraction: 0.94, blendDuration: 0)

        return HStack(alignment: .top, spacing: isTriplePane ? 8 : 15) {
            MusicPlayerView(albumArtNamespace: albumArtNamespace, isCompact: isTriplePane)

            if audioRouting.showPanelInHome {
                AudioOutputPanelView()
                    .frame(width: rightPaneWidth)
                    .onHover { isHovering in
                        vm.isHoveringCalendar = isHovering
                    }
                    .onDisappear { vm.isHoveringCalendar = false }
                    .transition(.opacity)
            } else if playingNext.showQueueInHome {
                PlayingNextView()
                    .frame(width: rightPaneWidth)
                    .onHover { isHovering in
                        vm.isHoveringCalendar = isHovering
                    }
                    .onDisappear { vm.isHoveringCalendar = false }
                    .transition(.opacity)
            } else if showCalendar {
                CalendarView()
                    .frame(width: rightPaneWidth)
                    .onHover { isHovering in
                        vm.isHoveringCalendar = isHovering
                    }
                    .onDisappear { vm.isHoveringCalendar = false }
                    .environmentObject(vm)
                    .transition(.opacity)
            }

            if shouldShowCamera {
                CameraPreviewView(webcamManager: webcamManager)
                    .scaledToFit()
                    .frame(maxWidth: isTriplePane ? 116 : nil)
                    .opacity(vm.notchState == .closed ? 0 : 1)
                    .blur(radius: (reduceMotion || vm.notchState != .closed) ? 0 : 20)
                    .animation(cameraAnimation, value: shouldShowCamera)
            }
        }
        .transition(
            reduceMotion
                ? .opacity
                : .asymmetric(insertion: .opacity.combined(with: .move(edge: .top)), removal: .opacity)
        )
        .blur(radius: (reduceMotion || vm.notchState != .closed) ? 0 : 30)
    }
}

struct MusicSliderView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var autoMixMonitor = AppleMusicAutoMixMonitor.shared
    @Default(.showAutoMixIndicator) private var showAutoMixIndicator
    @Default(.showAudioChainBadge) private var showAudioChainBadge
    @Default(.sliderColor) private var sliderColor
    @Default(.playerColorTinting) private var playerColorTinting
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData
    @Binding var sliderValue: Double
    @Binding var duration: Double
    @Binding var lastDragged: Date
    var color: NSColor
    @Binding var dragging: Bool
    let currentDate: Date
    let timestampDate: Date
    let elapsedTime: Double
    let playbackRate: Double
    let isPlaying: Bool
    var onValueChange: (Double) -> Void

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    var body: some View {
        let safeDuration = duration.isFinite ? max(0, duration) : 0
        let tintColor = playerColorTinting
            ? Color(nsColor: color).ensureMinimumBrightness(factor: 0.65)
            : .gray
        let isAutoMixing = autoMixMonitor.isMixing && showAutoMixIndicator
        VStack {
            CustomSlider(
                value: $sliderValue,
                range: 0...safeDuration,
                color: sliderColor == SliderColorEnum.albumArt
                    ? Color(nsColor: color).ensureMinimumBrightness(factor: 0.8)
                    : sliderColor == SliderColorEnum.accent ? reactiveAccent : .white,
                dragging: $dragging,
                lastDragged: $lastDragged,
                onValueChange: onValueChange
            )
            .frame(height: 10, alignment: .center)

            HStack(spacing: 4) {
                Text(timeString(from: sliderValue))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 4)
                if isAutoMixing {
                    AutoMixBadgeView(accent: tintColor, compact: true)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))
                } else if showAudioChainBadge {
                    AudioChainBadgeView(
                        style: .compact,
                        accentColor: playerColorTinting ? tintColor : nil,
                        onTap: { AudioOutputRoutingMenu.shared.togglePanel() }
                    )
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))
                }
                Spacer(minLength: 4)
                Text(timeString(from: safeDuration))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            .animation(
                reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.94),
                value: isAutoMixing
            )
            .animation(
                reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.94),
                value: showAudioChainBadge
            )
            .fontWeight(.medium)
            .foregroundColor(
                playerColorTinting
                    ? Color(nsColor: color).ensureMinimumBrightness(factor: 0.6) : .gray
            )
            .font(.caption)
        }
        .onAppear {
            sliderValue = MusicManager.shared.estimatedPlaybackPosition()
        }
        .onChange(of: timestampDate) {
            guard !dragging, timestampDate.timeIntervalSince(lastDragged) > -1 else { return }
            sliderValue = MusicManager.shared.estimatedPlaybackPosition()
        }
        .onChange(of: currentDate) {
            guard !dragging, currentDate.timeIntervalSince(lastDragged) > 1.0 else { return }
            sliderValue = MusicManager.shared.estimatedPlaybackPosition(at: currentDate)
        }
    }

    func timeString(from seconds: Double) -> String {
        let clamped = seconds.isFinite ? max(0, seconds) : 0
        let totalSeconds = Int(clamped)
        let totalMinutes = totalSeconds / 60
        let remainingSeconds = totalSeconds % 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
        } else {
            return String(format: "%d:%02d", minutes, remainingSeconds)
        }
    }
}

struct CustomSlider: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var value: Double
    var range: ClosedRange<Double>
    var color: Color = .white
    @Binding var dragging: Bool
    @Binding var lastDragged: Date
    var onValueChange: ((Double) -> Void)?
    var onDragChange: ((Double) -> Void)?
    @State private var holdsNotchOpen: Bool = false

    private var dragAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.1)
            : .spring(response: 0.28, dampingFraction: 0.94)
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = CGFloat(dragging ? 9 : 5)
            let rangeSpan = range.upperBound - range.lowerBound

            let progress = rangeSpan == .zero ? 0 : (value - range.lowerBound) / rangeSpan
            let filledTrackWidth = width > 0 ? min(max(progress, 0), 1) * width : 0

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(.gray.opacity(0.3))
                    .frame(height: height)

                Rectangle()
                    .fill(color)
                    .frame(width: filledTrackWidth, height: height)
            }
            .cornerRadius(height / 2)
            .frame(height: 10)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard width > 0 else { return }
                        if !holdsNotchOpen {
                            holdsNotchOpen = true
                            SharingStateManager.shared.beginInteraction()
                        }
                        withAnimation(dragAnimation) {
                            dragging = true
                        }
                        let newValue = range.lowerBound + Double(gesture.location.x / width) * rangeSpan
                        if newValue.isFinite {
                            value = min(max(newValue, range.lowerBound), range.upperBound)
                            onDragChange?(value)
                        }
                    }
                    .onEnded { _ in
                        onValueChange?(value)
                        dragging = false
                        lastDragged = Date()
                        if holdsNotchOpen {
                            holdsNotchOpen = false
                            SharingStateManager.shared.endInteraction()
                        }
                    }
            )
            .onDisappear {
                if holdsNotchOpen {
                    holdsNotchOpen = false
                    SharingStateManager.shared.endInteraction()
                }
            }
            .animation(dragAnimation, value: dragging)
        }
    }
}
