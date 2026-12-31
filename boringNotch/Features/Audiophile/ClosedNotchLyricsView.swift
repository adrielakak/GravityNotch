//
//  ClosedNotchLyricsView.swift
//  boringNotch
//
//  Closed-notch synced lyrics wing reusing GravityNotch's MusicManager synced lyrics
//  (Apple Music word-by-word timing + LRCLIB line-level fallback) and drift-smoothed
//  playback clock. Includes static 1:1 preview variant for NotchLiveStudioView.
//

import Defaults
import SwiftUI

public extension Defaults.Keys {
    /// Displays a single-line synced lyric strip integrated cleanly inside the closed notch (opt-in).
    static let enableClosedNotchLyrics = Key<Bool>("enableClosedNotchLyrics", default: false)
}

/// Live closed-notch synced lyrics wing with Apple Music word-by-word progressive illumination,
/// LRCLIB crossfade fallback, soft horizontal edge-fade mask, strict menu-bar width cap, and
/// automatic Low Power Mode / Display Sleep / Fullscreen pause hygiene.
public struct ClosedNotchLyricsView: View {
    public static let minAdaptiveWidth: CGFloat = 170
    public static let maxAdaptiveWidth: CGFloat = 256
    public static let defaultMaxWidth: CGFloat = 190

    public var maxWidth: CGFloat
    public var closedHeight: CGFloat
    public var isFullscreen: Bool
    public var accentColor: Color?
    public var isPresented: Bool
    public var onActiveContentChange: ((Bool) -> Void)?

    private final class LastLyricStateBox {
        var value: ClosedNotchLyricState?
    }

    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Default(.enableClosedNotchLyrics) private var enableClosedNotchLyrics
    @Default(.enableLyrics) private var enableLyrics

    @State private var cachedLines: [ClosedLyricLineInput] = []
    @State private var hasWordTimedSource: Bool = false
    @State private var lastStateBox = LastLyricStateBox()
    @State private var clearLastStateTask: Task<Void, Never>?

    public init(
        maxWidth: CGFloat = ClosedNotchLyricsView.defaultMaxWidth,
        closedHeight: CGFloat = 32,
        isFullscreen: Bool = false,
        accentColor: Color? = nil,
        isPresented: Bool = true,
        onActiveContentChange: ((Bool) -> Void)? = nil
    ) {
        self.maxWidth = maxWidth
        self.closedHeight = closedHeight
        self.isFullscreen = isFullscreen
        self.accentColor = accentColor
        self.isPresented = isPresented
        self.onActiveContentChange = onActiveContentChange
    }

    /// Computes a safe closed-notch lyrics width (`170...210pt`) so the wing never collides with menu bar items.
    public static func adaptiveMaxWidth(for screenWidth: CGFloat?) -> CGFloat {
        guard let screenWidth, screenWidth.isFinite, screenWidth > 0 else {
            return defaultMaxWidth
        }
        if screenWidth < 1350 {
            return minAdaptiveWidth
        }
        if screenWidth < 1680 {
            return defaultMaxWidth
        }
        return maxAdaptiveWidth
    }

    /// Returns true when `MusicManager.shared` currently holds synced or word-timed lyrics for the active track.
    @MainActor
    public static var hasSyncedLyrics: Bool {
        hasSyncedLyrics(in: .shared)
    }

    /// Returns true when the given `MusicManager` holds synced or word-timed lyrics for the active track.
    @MainActor
    static func hasSyncedLyrics(in musicManager: MusicManager) -> Bool {
        !musicManager.timedLyrics.isEmpty || !musicManager.syncedLyrics.isEmpty
    }

    /// Convenience eligibility check for `ContentView` / `NotchPriorityArbiter` integration.
    @MainActor
    public static func isEligibleToDisplay(isFullscreen: Bool = false) -> Bool {
        isEligibleToDisplay(
            musicManager: .shared,
            coordinator: .shared,
            isFullscreen: isFullscreen
        )
    }

    /// Internal overload accepting explicit dependencies for `ContentView` / `NotchPriorityArbiter`.
    @MainActor
    static func isEligibleToDisplay(
        musicManager: MusicManager,
        coordinator: BoringViewCoordinator,
        isFullscreen: Bool = false
    ) -> Bool {
        guard Defaults[.enableClosedNotchLyrics],
              Defaults[.enableLyrics],
              hasSyncedLyrics(in: musicManager) else {
            return false
        }
        return ClosedLyricsTickerEngine.isEligible(
            isEnabled: true,
            isPlaying: musicManager.isPlaying,
            isLowPowerMode: coordinator.isLowPowerMode,
            isFullscreen: isFullscreen,
            isDisplayAsleep: coordinator.isDisplayAsleep
        )
    }

    private var clampedMaxWidth: CGFloat {
        min(max(maxWidth, 120), Self.maxAdaptiveWidth)
    }

    private var characterBudget: Int {
        // ~6.1pt average advance at 11.5pt semibold SF Pro; leaves subtle edge-fade breathing room.
        min(max(Int((clampedMaxWidth / 6.1).rounded(.down)), 22), 36)
    }

    private var lyricsFingerprint: String {
        let firstTimed = musicManager.timedLyrics.first?.begin ?? -1
        let firstWordCount = musicManager.timedLyrics.first?.words.count ?? 0
        let firstSynced = musicManager.syncedLyrics.first?.time ?? -1
        return "\(musicManager.songTitle)|\(musicManager.artistName)|\(musicManager.timedLyrics.count)|\(firstWordCount)|\(musicManager.syncedLyrics.count)|\(firstTimed)|\(firstSynced)"
    }

    private var isPlaybackEligible: Bool {
        enableClosedNotchLyrics
            && enableLyrics
            && Self.hasSyncedLyrics(in: musicManager)
            && ClosedLyricsTickerEngine.isEligible(
                isEnabled: true,
                isPlaying: musicManager.isPlaying,
                isLowPowerMode: coordinator.isLowPowerMode,
                isFullscreen: isFullscreen,
                isDisplayAsleep: coordinator.isDisplayAsleep
            )
    }

    private var shouldRunTimeline: Bool {
        isPresented && isPlaybackEligible
    }

    private var timelineInterval: Double {
        reduceMotion ? (1.0 / 6.0) : (1.0 / 30.0)
    }

    public var body: some View {
        ZStack(alignment: .center) {
            if shouldRunTimeline {
                TimelineView(
                    .animation(
                        minimumInterval: timelineInterval,
                        paused: !shouldRunTimeline
                    )
                ) { context in
                    let activeLines = cachedLines.isEmpty
                        ? Self.buildLines(from: musicManager).lines
                        : cachedLines
                    let elapsed = musicManager.smoothedPlaybackPosition(at: context.date)
                    let liveState = ClosedLyricsTickerEngine.evaluate(
                        ClosedLyricsEvaluationInput(
                            isEnabled: enableClosedNotchLyrics && enableLyrics,
                            isPlaying: musicManager.isPlaying,
                            isLowPowerMode: coordinator.isLowPowerMode,
                            isFullscreen: isFullscreen,
                            isDisplayAsleep: coordinator.isDisplayAsleep,
                            elapsed: elapsed,
                            lines: activeLines,
                            maxCharacters: characterBudget
                        )
                    )
                    let displayedState = resolveDisplayedState(liveState: liveState)

                    lyricStage(for: displayedState)
                        .onChange(of: liveState != nil, initial: true) { _, hasLive in
                            handleActiveContentChange(hasLive)
                        }
                }
            } else {
                lyricStage(for: lastStateBox.value)
            }
        }
        .onAppear {
            rebuildCachedLines()
        }
        .onChange(of: lyricsFingerprint) { _, _ in
            rebuildCachedLines()
        }
        .onChange(of: shouldRunTimeline) { _, running in
            if !running {
                handleActiveContentChange(false)
            }
        }
        .onDisappear {
            clearLastStateTask?.cancel()
            clearLastStateTask = nil
        }
    }

    private func resolveDisplayedState(liveState: ClosedNotchLyricState?) -> ClosedNotchLyricState? {
        if let liveState {
            lastStateBox.value = liveState
            return liveState
        }
        return lastStateBox.value
    }

    @ViewBuilder
    private func lyricStage(for displayedState: ClosedNotchLyricState?) -> some View {
        if let displayedState {
            ClosedNotchLyricContentView(
                state: displayedState,
                maxWidth: clampedMaxWidth,
                closedHeight: closedHeight,
                accentColor: accentColor,
                reduceMotion: reduceMotion
            )
            .padding(.bottom, 5)
        } else {
            Color.clear
                .frame(width: clampedMaxWidth, height: closedHeight + 5)
        }
    }

    private func handleActiveContentChange(_ hasActive: Bool) {
        let effectiveActive = hasActive && shouldRunTimeline
        onActiveContentChange?(effectiveActive)
        clearLastStateTask?.cancel()
        if !effectiveActive {
            clearLastStateTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                lastStateBox.value = nil
            }
        } else {
            clearLastStateTask = nil
        }
    }

    private func rebuildCachedLines() {
        let built = Self.buildLines(from: musicManager)
        cachedLines = built.lines
        hasWordTimedSource = built.hasWords
    }

    @MainActor
    private static func buildLines(from musicManager: MusicManager) -> (lines: [ClosedLyricLineInput], hasWords: Bool) {
        if !musicManager.timedLyrics.isEmpty {
            var anyWords = false
            let lines = musicManager.timedLyrics.map { line in
                if !line.words.isEmpty {
                    anyWords = true
                }
                return ClosedLyricLineInput(
                    begin: line.begin,
                    end: line.end,
                    text: line.text,
                    words: line.words.map { word in
                        ClosedLyricWordInput(
                            begin: word.begin,
                            end: word.end,
                            text: word.text,
                            followedBySpace: word.followedBySpace
                        )
                    }
                )
            }
            return (lines, anyWords)
        } else if !musicManager.syncedLyrics.isEmpty {
            let lines = musicManager.syncedLyrics.map { entry in
                ClosedLyricLineInput(
                    begin: entry.time,
                    end: nil,
                    text: entry.text,
                    words: []
                )
            }
            return (lines, false)
        }
        return ([], false)
    }
}

// MARK: - Static Preview Variant for NotchLiveStudioView

/// Static, zero-timer 1:1 preview of the closed-notch synced lyrics wing for `NotchLiveStudioView`.
public struct ClosedNotchLyricsPreviewView: View {
    public var state: ClosedNotchLyricState
    public var maxWidth: CGFloat
    public var closedHeight: CGFloat
    public var accentColor: Color?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public static let defaultPreviewState = ClosedNotchLyricState(
        lineIndex: 0,
        kind: .line,
        fullText: "Waiting in a car, waiting for a ride in the dark",
        displayText: "Waiting in a car, waiting for",
        words: [
            ClosedLyricWordState(index: 0, text: "Waiting", followedBySpace: true, progress: 1.0),
            ClosedLyricWordState(index: 1, text: "in", followedBySpace: true, progress: 1.0),
            ClosedLyricWordState(index: 2, text: "a", followedBySpace: true, progress: 1.0),
            ClosedLyricWordState(index: 3, text: "car,", followedBySpace: true, progress: 0.65),
            ClosedLyricWordState(index: 4, text: "waiting", followedBySpace: true, progress: 0.0),
            ClosedLyricWordState(index: 5, text: "for", followedBySpace: false, progress: 0.0)
        ],
        lineProgress: 0.52,
        isWindowed: true,
        hasLeadingEllipsis: false,
        hasTrailingEllipsis: true
    )

    public init(
        state: ClosedNotchLyricState = ClosedNotchLyricsPreviewView.defaultPreviewState,
        maxWidth: CGFloat = 176,
        closedHeight: CGFloat = 32,
        accentColor: Color? = nil
    ) {
        self.state = state
        self.maxWidth = maxWidth
        self.closedHeight = closedHeight
        self.accentColor = accentColor
    }

    public var body: some View {
        ClosedNotchLyricContentView(
            state: state,
            maxWidth: min(max(maxWidth, 120), ClosedNotchLyricsView.maxAdaptiveWidth),
            closedHeight: closedHeight,
            accentColor: accentColor,
            reduceMotion: reduceMotion
        )
    }
}

// MARK: - Shared 1:1 Visual Renderer

private struct ClosedNotchLyricContentView: View {
    let state: ClosedNotchLyricState
    let maxWidth: CGFloat
    let closedHeight: CGFloat
    let accentColor: Color?
    let reduceMotion: Bool

    @State private var measuredTextWidth: CGFloat = 0

    private var isPersianOrArabic: Bool {
        state.displayText.unicodeScalars.contains { scalar in
            scalar.value >= 0x0600 && scalar.value <= 0x06FF
        }
    }

    private var lyricFont: Font {
        if isPersianOrArabic {
            return .custom("Vazirmatn-Regular", size: 11.5)
        }
        return .system(size: 11.5, weight: .semibold)
    }

    private var lineTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .opacity
                .combined(with: .offset(y: 6))
                .combined(with: .scale(scale: 0.97)),
            removal: .opacity
                .combined(with: .offset(y: -6))
                .combined(with: .scale(scale: 0.97))
        )
    }

    private var lineAnimation: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.16)
            : .spring(response: 0.36, dampingFraction: 0.94)
    }

    private var innerVisibleWidth: CGFloat {
        max(60, maxWidth - 12)
    }

    private var horizontalOverflow: CGFloat {
        max(0, measuredTextWidth - innerVisibleWidth)
    }

    private var currentScrollOffset: CGFloat {
        guard horizontalOverflow > 0.5 else { return 0 }
        let ratio = ClosedLyricsTickerEngine.horizontalScrollRatio(
            focalProgress: state.focalProgress,
            visibleWidth: Double(innerVisibleWidth),
            contentWidth: Double(measuredTextWidth),
            isWordTimed: !state.fullWords.isEmpty
        )
        return horizontalOverflow * CGFloat(ratio)
    }

    var body: some View {
        let overflow = horizontalOverflow
        let scrollOffset = currentScrollOffset
        let isOverflowing = overflow > 0.5

        Group {
            switch state.kind {
            case .instrumentalBreak:
                instrumentalDotsView
                    .frame(height: closedHeight, alignment: .center)
                    .id("instrumental-\(state.lineIndex)")
                    .transition(.opacity)
            case .line:
                Color.clear
                    .frame(width: maxWidth, height: closedHeight)
                    .overlay(alignment: isOverflowing ? .leading : .center) {
                        lyricLineBody
                            .fixedSize(horizontal: true, vertical: false)
                            .background(
                                GeometryReader { proxy in
                                    Color.clear
                                        .onAppear {
                                            if abs(proxy.size.width - measuredTextWidth) > 0.5 {
                                                measuredTextWidth = proxy.size.width
                                            }
                                        }
                                        .onChange(of: proxy.size.width) { _, width in
                                            if abs(width - measuredTextWidth) > 0.5 {
                                                measuredTextWidth = width
                                            }
                                        }
                                }
                            )
                            .padding(.horizontal, 6)
                            .offset(x: isOverflowing ? -scrollOffset : 0)
                            .animation(
                                reduceMotion ? nil : .linear(duration: 0.08),
                                value: scrollOffset
                            )
                    }
                    .clipped()
                    .mask(horizontalEdgeFadeMask(overflow: overflow, scrollOffset: scrollOffset))
            }
        }
        .animation(lineAnimation, value: state.lineIndex)
        .animation(.easeInOut(duration: 0.18), value: state.kind)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.kind == .instrumentalBreak ? String(localized: "Instrumental break") : state.fullText)
    }

    @ViewBuilder
    private var lyricLineBody: some View {
        if !state.fullWords.isEmpty {
            wordIlluminatedText(state.fullWords)
                .font(lyricFont)
                .tracking(isPersianOrArabic ? 0 : -0.12)
                .lineLimit(1)
                .id("line-\(state.lineIndex)")
                .transition(lineTransition)
        } else {
            Text(verbatim: state.fullText)
                .font(lyricFont)
                .tracking(isPersianOrArabic ? 0 : -0.12)
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(1)
                .id("line-\(state.lineIndex)")
                .transition(lineTransition)
        }
    }

    private func wordIlluminatedText(_ words: [ClosedLyricWordState]) -> Text {
        var combined = Text(verbatim: "")
        for (offset, word) in words.enumerated() {
            let opacity: Double
            if reduceMotion {
                opacity = word.progress >= 0.15 ? 0.96 : 0.44
            } else if word.progress <= 0.0 {
                opacity = 0.40
            } else if word.progress >= 1.0 {
                opacity = 0.94
            } else {
                // Smoothstep illumination sweep: active syllable blooms gently to full white.
                let t = word.progress
                let smooth = t * t * (3.0 - 2.0 * t)
                opacity = 0.40 + 0.60 * smooth
            }

            let trailingSpace = (word.followedBySpace && offset < words.count - 1) ? " " : ""
            combined = combined + Text(verbatim: word.text + trailingSpace)
                .foregroundColor(.white.opacity(opacity))
        }
        return combined
    }

    private var instrumentalDotsView: some View {
        let dotTint = accentColor ?? Color.white
        return HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                let opacity = instrumentalDotOpacity(index: index, progress: state.lineProgress)
                let scale: CGFloat = reduceMotion ? 1.0 : CGFloat(0.86 + 0.20 * opacity)
                Circle()
                    .fill(dotTint.opacity(opacity))
                    .frame(width: 3.5, height: 3.5)
                    .scaleEffect(scale)
            }
        }
        .padding(.horizontal, 4)
    }

    private func instrumentalDotOpacity(index: Int, progress: Double) -> Double {
        if reduceMotion {
            return 0.55
        }
        let phase = (progress * 3.0) - Double(index)
        let clamped = min(1.0, max(0.0, phase))
        return 0.30 + 0.62 * clamped
    }

    private func horizontalEdgeFadeMask(overflow: CGFloat, scrollOffset: CGFloat) -> some View {
        let fadeLeading = overflow > 0.5 && scrollOffset > 2
        let fadeTrailing = overflow > 0.5 && (overflow - scrollOffset) > 2
        let leadingStop: CGFloat = fadeLeading ? 0.10 : 0.0
        let trailingStop: CGFloat = fadeTrailing ? 0.88 : 1.0

        return LinearGradient(
            stops: [
                .init(color: fadeLeading ? .clear : .black, location: 0.0),
                .init(color: .black, location: leadingStop),
                .init(color: .black, location: trailingStop),
                .init(color: fadeTrailing ? .clear : .black, location: 1.0)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}
