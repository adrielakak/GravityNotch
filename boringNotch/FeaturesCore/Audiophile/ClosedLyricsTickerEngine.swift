//
//  ClosedLyricsTickerEngine.swift
//  boringNotch
//
//  Pure Foundation engine driving the closed-notch synced lyrics wing.
//  Supports Apple Music word/syllable illumination, LRCLIB line-level fallback,
//  instrumental break detection (>5s gap), smart horizontal windowing for long
//  lines, and strict power/display/fullscreen eligibility gating.
//  Compiled into both `boringNotch` and `boringNotchTests` via `FeaturesCore`.
//

import Foundation

/// Pure input representation of a word or syllable with exact timing (Apple Music TTML / word-synced LRCLIB).
public struct ClosedLyricWordInput: Equatable, Hashable, Sendable {
    public let begin: Double
    public let end: Double
    public let text: String
    public let followedBySpace: Bool

    public init(
        begin: Double,
        end: Double,
        text: String,
        followedBySpace: Bool = true
    ) {
        self.begin = begin
        self.end = max(begin, end)
        self.text = text
        self.followedBySpace = followedBySpace
    }
}

/// Pure input representation of a synced lyric line.
public struct ClosedLyricLineInput: Equatable, Hashable, Sendable {
    public let begin: Double
    public let end: Double?
    public let text: String
    /// Empty for line-only LRCLIB lyrics; populated for Apple Music or word-synced LRCLIB lyrics.
    public let words: [ClosedLyricWordInput]

    public init(
        begin: Double,
        end: Double? = nil,
        text: String,
        words: [ClosedLyricWordInput] = []
    ) {
        self.begin = begin
        if let end {
            self.end = max(begin, end)
        } else {
            self.end = nil
        }
        self.text = text
        self.words = words
    }
}

/// Computed render state for one visible word or syllable inside the closed-notch lyric wing.
public struct ClosedLyricWordState: Equatable, Hashable, Sendable {
    /// Original index within the parent lyric line for stable view identity across frames.
    public let index: Int
    public let text: String
    public let followedBySpace: Bool
    /// Normalized illumination progress in `0.0...1.0`.
    public let progress: Double

    public init(
        index: Int,
        text: String,
        followedBySpace: Bool,
        progress: Double
    ) {
        self.index = index
        self.text = text
        self.followedBySpace = followedBySpace
        self.progress = ClosedLyricsTickerEngine.clamp01(progress)
    }

    public var isActive: Bool {
        progress > 0.0 && progress < 1.0
    }

    public var isCompleted: Bool {
        progress >= 1.0
    }
}

/// Content mode emitted by `ClosedLyricsTickerEngine`.
public enum ClosedNotchLyricContentKind: Equatable, Hashable, Sendable {
    case line
    case instrumentalBreak
}

/// Snapshot evaluated for a single instant of playback in the closed-notch lyrics wing.
public struct ClosedNotchLyricState: Equatable, Hashable, Sendable {
    /// Active line index in the input sequence, or `-1` during a long intro instrumental break.
    public let lineIndex: Int
    public let kind: ClosedNotchLyricContentKind
    /// Complete active line text (or `•••` during an instrumental break).
    public let fullText: String
    /// Horizontally windowed text fitted to the closed-notch character budget (or `•••`).
    public let displayText: String
    /// Visible word/syllable states with progressive illumination; empty for line-only LRCLIB or breaks.
    public let words: [ClosedLyricWordState]
    /// Complete word/syllable states across the full active line for continuous teleprompter gliding; empty for line-only LRCLIB or breaks.
    public let fullWords: [ClosedLyricWordState]
    /// Normalized progress across the active line or instrumental break (`0.0...1.0`).
    public let lineProgress: Double
    /// Continuous monotonic horizontal focus progress (`0.0...1.0`) along `fullText`.
    public let focalProgress: Double
    /// True when the active line exceeded `maxCharacters` and was horizontally windowed.
    public let isWindowed: Bool
    /// True when earlier characters of the active line extend off the leading edge.
    public let hasLeadingEllipsis: Bool
    /// True when upcoming characters of the active line extend off the trailing edge.
    public let hasTrailingEllipsis: Bool

    public var hasWordTiming: Bool {
        kind == .line && (!fullWords.isEmpty || !words.isEmpty)
    }

    public init(
        lineIndex: Int,
        kind: ClosedNotchLyricContentKind,
        fullText: String,
        displayText: String,
        words: [ClosedLyricWordState],
        lineProgress: Double,
        isWindowed: Bool,
        hasLeadingEllipsis: Bool,
        hasTrailingEllipsis: Bool,
        fullWords: [ClosedLyricWordState]? = nil,
        focalProgress: Double? = nil
    ) {
        self.lineIndex = lineIndex
        self.kind = kind
        self.fullText = fullText
        self.displayText = displayText
        self.words = words
        self.fullWords = fullWords ?? words
        self.lineProgress = ClosedLyricsTickerEngine.clamp01(lineProgress)
        self.focalProgress = ClosedLyricsTickerEngine.clamp01(focalProgress ?? lineProgress)
        self.isWindowed = isWindowed
        self.hasLeadingEllipsis = hasLeadingEllipsis
        self.hasTrailingEllipsis = hasTrailingEllipsis
    }
}

/// All inputs required to deterministically evaluate closed-notch synced lyrics.
public struct ClosedLyricsEvaluationInput: Equatable, Sendable {
    public let isEnabled: Bool
    public let isPlaying: Bool
    public let isLowPowerMode: Bool
    public let isFullscreen: Bool
    public let isDisplayAsleep: Bool
    public let elapsed: Double
    public let lines: [ClosedLyricLineInput]
    public let maxCharacters: Int
    public let instrumentalGapThreshold: Double

    public init(
        isEnabled: Bool,
        isPlaying: Bool,
        isLowPowerMode: Bool = false,
        isFullscreen: Bool = false,
        isDisplayAsleep: Bool = false,
        elapsed: Double,
        lines: [ClosedLyricLineInput],
        maxCharacters: Int = ClosedLyricsTickerEngine.defaultMaxCharacters,
        instrumentalGapThreshold: Double = ClosedLyricsTickerEngine.defaultInstrumentalGapThreshold
    ) {
        self.isEnabled = isEnabled
        self.isPlaying = isPlaying
        self.isLowPowerMode = isLowPowerMode
        self.isFullscreen = isFullscreen
        self.isDisplayAsleep = isDisplayAsleep
        self.elapsed = elapsed
        self.lines = lines
        self.maxCharacters = maxCharacters
        self.instrumentalGapThreshold = instrumentalGapThreshold
    }
}

/// Pure deterministic engine computing the closed-notch lyric state at a given playback timestamp.
public enum ClosedLyricsTickerEngine {
    public static let instrumentalBreakIndicator = "•••"
    public static let defaultMaxCharacters = 32
    public static let defaultInstrumentalGapThreshold: Double = 5.0
    private static let minimumWindowCharacters = 8
    private static let outroGraceDuration: Double = 2.0

    /// Strict eligibility gate matching GravityNotch's battery and fullscreen hygiene rules.
    public static func isEligible(
        isEnabled: Bool,
        isPlaying: Bool,
        isLowPowerMode: Bool,
        isFullscreen: Bool,
        isDisplayAsleep: Bool
    ) -> Bool {
        isEnabled && isPlaying && !isLowPowerMode && !isFullscreen && !isDisplayAsleep
    }

    /// Evaluates the active closed-notch lyric state, returning `nil` when ineligible or silent.
    public static func evaluate(_ input: ClosedLyricsEvaluationInput) -> ClosedNotchLyricState? {
        guard isEligible(
            isEnabled: input.isEnabled,
            isPlaying: input.isPlaying,
            isLowPowerMode: input.isLowPowerMode,
            isFullscreen: input.isFullscreen,
            isDisplayAsleep: input.isDisplayAsleep
        ) else {
            return nil
        }

        guard input.elapsed.isFinite, input.elapsed >= 0 else { return nil }
        guard !input.lines.isEmpty else { return nil }

        let threshold = max(0.5, input.instrumentalGapThreshold)
        let maxChars = max(minimumWindowCharacters, input.maxCharacters)
        let elapsed = input.elapsed
        let lines = input.lines

        // Before the first timed lyric: emit instrumental break only for intros strictly longer than threshold.
        if elapsed < lines[0].begin {
            guard lines[0].begin > threshold else { return nil }
            let progress = lines[0].begin > 0 ? clamp01(elapsed / lines[0].begin) : 0
            return instrumentalState(lineIndex: -1, progress: progress)
        }

        // Binary search for the last line whose `begin <= elapsed`.
        let activeIdx = activeLineIndex(in: lines, at: elapsed)
        let line = lines[activeIdx]
        let nextLine = (activeIdx + 1 < lines.count) ? lines[activeIdx + 1] : nil
        let trimmedText = normalizeDisplayText(line.text)

        // Explicit instrumental placeholder line (empty or music note marker in LRC/TTML).
        if isExplicitInstrumentalMarker(trimmedText) {
            let breakEnd = nextLine?.begin ?? line.end
            if let breakEnd, breakEnd > line.begin {
                let progress = clamp01((elapsed - line.begin) / (breakEnd - line.begin))
                return instrumentalState(lineIndex: activeIdx, progress: progress)
            }
            return nil
        }

        // Check for an instrumental gap (> threshold) after the current line finishes.
        if let explicitEnd = resolvedExplicitEnd(for: line) {
            if let nextLine {
                let gap = nextLine.begin - explicitEnd
                if gap > threshold, elapsed >= explicitEnd {
                    let progress = clamp01((elapsed - explicitEnd) / gap)
                    return instrumentalState(lineIndex: activeIdx, progress: progress)
                }
            } else if elapsed > explicitEnd + outroGraceDuration {
                // Past the final line's outro grace window: avoid freezing stale lyrics.
                return nil
            }
        } else if let nextLine {
            // Line-only LRCLIB: estimate a conservative sung end before declaring an instrumental break.
            let estimatedEnd = line.begin + estimatedSungDuration(for: trimmedText)
            let gap = nextLine.begin - estimatedEnd
            if gap > threshold, elapsed >= estimatedEnd {
                let progress = clamp01((elapsed - estimatedEnd) / gap)
                return instrumentalState(lineIndex: activeIdx, progress: progress)
            }
        }

        // Word-by-word timed line (Apple Music TTML or word-synced LRCLIB).
        if !line.words.isEmpty {
            return evaluateWordTimedLine(
                line: line,
                lineIndex: activeIdx,
                nextLine: nextLine,
                elapsed: elapsed,
                maxCharacters: maxChars
            )
        }

        // Line-only synced fallback (standard LRCLIB).
        return evaluateLineOnly(
            line: line,
            trimmedText: trimmedText,
            lineIndex: activeIdx,
            nextLine: nextLine,
            elapsed: elapsed,
            maxCharacters: maxChars
        )
    }

    // MARK: - Word-Timed Evaluation

    private static func evaluateWordTimedLine(
        line: ClosedLyricLineInput,
        lineIndex: Int,
        nextLine: ClosedLyricLineInput?,
        elapsed: Double,
        maxCharacters: Int
    ) -> ClosedNotchLyricState {
        let allWords: [ClosedLyricWordState] = line.words.enumerated().map { idx, word in
            let progress: Double
            if elapsed <= word.begin {
                progress = 0.0
            } else if word.end <= word.begin {
                progress = 1.0
            } else {
                progress = clamp01((elapsed - word.begin) / (word.end - word.begin))
            }
            return ClosedLyricWordState(
                index: idx,
                text: word.text,
                followedBySpace: word.followedBySpace,
                progress: progress
            )
        }

        let joinedFullText = joinWords(allWords)
        let fullText = joinedFullText.isEmpty ? normalizeDisplayText(line.text) : joinedFullText

        let lineEnd = max(
            line.end ?? 0,
            line.words.last?.end ?? nextLine?.begin ?? (line.begin + 1.0)
        )
        let lineProgress: Double
        if lineEnd > line.begin {
            lineProgress = clamp01((elapsed - line.begin) / (lineEnd - line.begin))
        } else {
            lineProgress = 1.0
        }

        let focalProgress = computeWordFocalProgress(words: allWords)

        if fullText.count <= maxCharacters {
            return ClosedNotchLyricState(
                lineIndex: lineIndex,
                kind: .line,
                fullText: fullText,
                displayText: fullText,
                words: allWords,
                lineProgress: lineProgress,
                isWindowed: false,
                hasLeadingEllipsis: false,
                hasTrailingEllipsis: false,
                fullWords: allWords,
                focalProgress: focalProgress
            )
        }

        // Choose focal word: currently active word, else most recently completed word, else first word.
        let focalIndex: Int
        if let activeWordIdx = allWords.firstIndex(where: { $0.isActive }) {
            focalIndex = activeWordIdx
        } else if let lastCompletedIdx = allWords.lastIndex(where: { $0.isCompleted }) {
            focalIndex = min(allWords.count - 1, lastCompletedIdx)
        } else {
            focalIndex = 0
        }

        var startIdx = focalIndex
        var endIdx = focalIndex

        // Expand around the focal word with slight lookahead bias (teleprompter feel) within maxCharacters.
        var expanded = true
        while expanded {
            expanded = false

            // Prefer showing upcoming words ahead of the active syllable first.
            if endIdx + 1 < allWords.count {
                let candidateLength = joinedLength(of: allWords, range: startIdx...(endIdx + 1))
                if candidateLength <= maxCharacters {
                    endIdx += 1
                    expanded = true
                }
            }

            if endIdx + 1 < allWords.count {
                let candidateLength = joinedLength(of: allWords, range: startIdx...(endIdx + 1))
                if candidateLength <= maxCharacters {
                    endIdx += 1
                    expanded = true
                }
            }

            if startIdx > 0 {
                let candidateLength = joinedLength(of: allWords, range: (startIdx - 1)...endIdx)
                if candidateLength <= maxCharacters {
                    startIdx -= 1
                    expanded = true
                }
            }
        }

        var windowedWords = Array(allWords[startIdx...endIdx])
        var displayText = joinWords(windowedWords)

        // Guard extreme edge case where a single word alone exceeds maxCharacters.
        if displayText.count > maxCharacters, windowedWords.count == 1 {
            let truncated = String(displayText.prefix(maxCharacters))
            let single = windowedWords[0]
            windowedWords = [
                ClosedLyricWordState(
                    index: single.index,
                    text: truncated,
                    followedBySpace: false,
                    progress: single.progress
                )
            ]
            displayText = truncated
        }

        return ClosedNotchLyricState(
            lineIndex: lineIndex,
            kind: .line,
            fullText: fullText,
            displayText: displayText,
            words: windowedWords,
            lineProgress: lineProgress,
            isWindowed: true,
            hasLeadingEllipsis: startIdx > 0,
            hasTrailingEllipsis: endIdx < allWords.count - 1,
            fullWords: allWords,
            focalProgress: focalProgress
        )
    }

    // MARK: - Line-Only Evaluation

    private static func evaluateLineOnly(
        line: ClosedLyricLineInput,
        trimmedText: String,
        lineIndex: Int,
        nextLine: ClosedLyricLineInput?,
        elapsed: Double,
        maxCharacters: Int
    ) -> ClosedNotchLyricState {
        let effectiveEnd = line.end
            ?? nextLine?.begin
            ?? (line.begin + estimatedSungDuration(for: trimmedText))
        let span = max(0.25, effectiveEnd - line.begin)
        let lineProgress = clamp01((elapsed - line.begin) / span)

        if trimmedText.count <= maxCharacters {
            return ClosedNotchLyricState(
                lineIndex: lineIndex,
                kind: .line,
                fullText: trimmedText,
                displayText: trimmedText,
                words: [],
                lineProgress: lineProgress,
                isWindowed: false,
                hasLeadingEllipsis: false,
                hasTrailingEllipsis: false,
                fullWords: [],
                focalProgress: lineProgress
            )
        }

        let window = sliceLineWindow(text: trimmedText, progress: lineProgress, maxCharacters: maxCharacters)
        return ClosedNotchLyricState(
            lineIndex: lineIndex,
            kind: .line,
            fullText: trimmedText,
            displayText: window.text,
            words: [],
            lineProgress: lineProgress,
            isWindowed: true,
            hasLeadingEllipsis: window.hasLeading,
            hasTrailingEllipsis: window.hasTrailing,
            fullWords: [],
            focalProgress: lineProgress
        )
    }

    // MARK: - Continuous Teleprompter Helpers

    /// Computes a monotonic normalized character position (`0.0...1.0`) across the full word-timed line.
    public static func computeWordFocalProgress(words: [ClosedLyricWordState]) -> Double {
        guard !words.isEmpty else { return 0.0 }
        var totalChars = 0.0
        var sungChars = 0.0

        for (offset, word) in words.enumerated() {
            let space = (word.followedBySpace && offset < words.count - 1) ? 1.0 : 0.0
            let weight = Double(word.text.count) + space
            totalChars += weight

            if word.progress >= 1.0 {
                sungChars += weight
            } else if word.progress > 0.0 {
                let t = clamp01(word.progress)
                let smooth = t * t * (3.0 - 2.0 * t)
                sungChars += weight * smooth
            }
        }

        guard totalChars > 0 else { return 0.0 }
        return clamp01(sungChars / totalChars)
    }

    /// Maps a continuous `focalProgress` (`0.0...1.0`) to a normalized horizontal scroll ratio (`0.0...1.0`).
    /// - Short lines (`contentWidth <= visibleWidth`) always return `0.0`.
    /// - Word-timed (Apple Music) glides smoothly so the active syllable sits near the ~42% reading sweet spot.
    /// - Line-only (LRCLIB) holds gently at the start (`0...0.12`), glides monotonically (`0.12...0.88`),
    ///   and rests gently at the end (`0.88...1.0`).
    public static func horizontalScrollRatio(
        focalProgress: Double,
        visibleWidth: Double,
        contentWidth: Double,
        isWordTimed: Bool
    ) -> Double {
        guard contentWidth.isFinite, visibleWidth.isFinite,
              visibleWidth > 0, contentWidth > visibleWidth else {
            return 0.0
        }

        let p = clamp01(focalProgress)
        let overflow = contentWidth - visibleWidth

        if isWordTimed {
            let targetX = p * contentWidth - visibleWidth * 0.42
            let clamped = min(overflow, max(0.0, targetX))
            return clamp01(clamped / overflow)
        } else {
            let hold = 0.12
            if p <= hold { return 0.0 }
            if p >= 1.0 - hold { return 1.0 }
            let u = clamp01((p - hold) / (1.0 - 2.0 * hold))
            // Gentle smoothstep ease-in-out for natural reading cadence.
            return clamp01(u * u * (3.0 - 2.0 * u))
        }
    }

    // MARK: - Windowing & Helpers

    private struct TextWindow {
        let text: String
        let hasLeading: Bool
        let hasTrailing: Bool
    }

    private static func sliceLineWindow(
        text: String,
        progress: Double,
        maxCharacters: Int
    ) -> TextWindow {
        let tokens = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)

        // Scripts without spaces (e.g. CJK) or single very long token: slice cleanly by Character index.
        if tokens.count <= 1 {
            let chars = Array(text)
            let maxStart = max(0, chars.count - maxCharacters)
            let start = min(maxStart, max(0, Int((Double(maxStart) * progress).rounded())))
            let end = min(chars.count, start + maxCharacters)
            return TextWindow(
                text: String(chars[start..<end]),
                hasLeading: start > 0,
                hasTrailing: end < chars.count
            )
        }

        // Token-aligned sliding window guided by `progress` so words are never cut in half.
        let totalLength = text.count
        let targetChar = Int((Double(totalLength) * progress).rounded())

        var focalToken = 0
        var cursor = 0
        for (idx, token) in tokens.enumerated() {
            let tokenEnd = cursor + token.count
            if targetChar <= tokenEnd {
                focalToken = idx
                break
            }
            focalToken = idx
            cursor = tokenEnd + 1
        }

        var startIdx = focalToken
        var endIdx = focalToken
        var currentLength = tokens[focalToken].count

        var expanded = true
        while expanded {
            expanded = false

            if endIdx + 1 < tokens.count {
                let nextCost = 1 + tokens[endIdx + 1].count
                if currentLength + nextCost <= maxCharacters {
                    endIdx += 1
                    currentLength += nextCost
                    expanded = true
                }
            }

            if startIdx > 0 {
                let prevCost = 1 + tokens[startIdx - 1].count
                if currentLength + prevCost <= maxCharacters {
                    startIdx -= 1
                    currentLength += prevCost
                    expanded = true
                }
            }
        }

        var sliceText = tokens[startIdx...endIdx].joined(separator: " ")
        if sliceText.count > maxCharacters {
            sliceText = String(sliceText.prefix(maxCharacters))
        }

        return TextWindow(
            text: sliceText,
            hasLeading: startIdx > 0,
            hasTrailing: endIdx < tokens.count - 1
        )
    }

    private static func activeLineIndex(in lines: [ClosedLyricLineInput], at elapsed: Double) -> Int {
        var low = 0
        var high = lines.count - 1
        var index = 0
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].begin <= elapsed {
                index = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return index
    }

    private static func resolvedExplicitEnd(for line: ClosedLyricLineInput) -> Double? {
        if let end = line.end, end > line.begin {
            return end
        }
        if let lastWordEnd = line.words.last?.end, lastWordEnd > line.begin {
            return lastWordEnd
        }
        return nil
    }

    private static func estimatedSungDuration(for text: String) -> Double {
        let base = Double(text.count) * 0.11 + 1.5
        return min(max(2.0, base), 8.0)
    }

    private static func isExplicitInstrumentalMarker(_ text: String) -> Bool {
        text.isEmpty || text == "♪" || text == "♫" || text == instrumentalBreakIndicator
    }

    private static func normalizeDisplayText(_ raw: String) -> String {
        raw
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func joinWords(_ words: [ClosedLyricWordState]) -> String {
        var result = ""
        for (offset, word) in words.enumerated() {
            result += word.text
            if word.followedBySpace && offset < words.count - 1 {
                result += " "
            }
        }
        return result
    }

    private static func joinedLength(of words: [ClosedLyricWordState], range: ClosedRange<Int>) -> Int {
        var total = 0
        for idx in range {
            total += words[idx].text.count
            if words[idx].followedBySpace && idx < range.upperBound {
                total += 1
            }
        }
        return total
    }

    private static func instrumentalState(lineIndex: Int, progress: Double) -> ClosedNotchLyricState {
        ClosedNotchLyricState(
            lineIndex: lineIndex,
            kind: .instrumentalBreak,
            fullText: instrumentalBreakIndicator,
            displayText: instrumentalBreakIndicator,
            words: [],
            lineProgress: progress,
            isWindowed: false,
            hasLeadingEllipsis: false,
            hasTrailingEllipsis: false
        )
    }

    @inline(__always)
    static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0.0 }
        return min(1.0, max(0.0, value))
    }
}
