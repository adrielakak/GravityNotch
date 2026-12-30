//
//  AudiophileFeaturesTests.swift
//  boringNotchTests
//
//  Comprehensive unit tests for CoreAudioFormatFormatter and ClosedLyricsTickerEngine.
//

import XCTest

final class AudiophileFeaturesTests: XCTestCase {

    // MARK: - CoreAudioFormatFormatter: Sample Rate Formatting

    func testSampleRateFormattingStandardRates() {
        XCTAssertEqual(CoreAudioFormatFormatter.formatSampleRate(44_100), "44.1 kHz")
        XCTAssertEqual(CoreAudioFormatFormatter.formatSampleRate(48_000), "48 kHz")
        XCTAssertEqual(CoreAudioFormatFormatter.formatSampleRate(88_200), "88.2 kHz")
        XCTAssertEqual(CoreAudioFormatFormatter.formatSampleRate(96_000), "96 kHz")
        XCTAssertEqual(CoreAudioFormatFormatter.formatSampleRate(176_400), "176.4 kHz")
        XCTAssertEqual(CoreAudioFormatFormatter.formatSampleRate(192_000), "192 kHz")
        XCTAssertEqual(CoreAudioFormatFormatter.formatSampleRate(384_000), "384 kHz")
    }

    func testSampleRateFormattingEdgeAndInvalidValues() {
        XCTAssertEqual(CoreAudioFormatFormatter.formatSampleRate(800), "800 Hz")
        XCTAssertNil(CoreAudioFormatFormatter.formatSampleRate(0))
        XCTAssertNil(CoreAudioFormatFormatter.formatSampleRate(-48_000))
        XCTAssertNil(CoreAudioFormatFormatter.formatSampleRate(.nan))
        XCTAssertNil(CoreAudioFormatFormatter.formatSampleRate(.infinity))
    }

    // MARK: - CoreAudioFormatFormatter: Full vs Compact & Bit Depth

    func testFullAndCompactFormattingWithAndWithoutBitDepth() {
        let airPods = AudioChainSnapshot(
            deviceName: "AirPods Pro",
            sampleRateHz: 48_000,
            bitDepth: nil,
            channelCount: 2,
            transportKind: .bluetooth
        )
        XCTAssertEqual(CoreAudioFormatFormatter.format(airPods, style: .full), "AirPods Pro · 48 kHz")
        XCTAssertEqual(CoreAudioFormatFormatter.format(airPods, style: .compact), "48 kHz")

        let usbDAC = AudioChainSnapshot(
            deviceName: "USB DAC",
            sampleRateHz: 96_000,
            bitDepth: 24,
            channelCount: 2,
            transportKind: .usb
        )
        XCTAssertEqual(CoreAudioFormatFormatter.format(usbDAC, style: .full), "USB DAC · 96 kHz · 24-bit")
        XCTAssertEqual(CoreAudioFormatFormatter.format(usbDAC, style: .compact), "96 kHz · 24-bit")

        let builtIn = AudioChainSnapshot(
            deviceName: "MacBook Pro",
            sampleRateHz: 48_000,
            bitDepth: nil,
            channelCount: 2,
            transportKind: .builtIn
        )
        XCTAssertEqual(CoreAudioFormatFormatter.format(builtIn, style: .full), "MacBook Pro · 48 kHz")
        XCTAssertEqual(CoreAudioFormatFormatter.format(builtIn, style: .compact), "48 kHz")

        let cdRate16Bit = AudioChainSnapshot(
            deviceName: "Studio Monitor",
            sampleRateHz: 44_100,
            bitDepth: 16,
            channelCount: 2,
            transportKind: .thunderbolt
        )
        XCTAssertEqual(CoreAudioFormatFormatter.format(cdRate16Bit, style: .full), "Studio Monitor · 44.1 kHz · 16-bit")
        XCTAssertEqual(CoreAudioFormatFormatter.format(cdRate16Bit, style: .compact), "44.1 kHz · 16-bit")
    }

    func testInvalidBitDepthsAreOmitted() {
        XCTAssertNil(CoreAudioFormatFormatter.formatBitDepth(nil))
        XCTAssertNil(CoreAudioFormatFormatter.formatBitDepth(0))
        XCTAssertNil(CoreAudioFormatFormatter.formatBitDepth(-16))
        XCTAssertNil(CoreAudioFormatFormatter.formatBitDepth(128))
        XCTAssertEqual(CoreAudioFormatFormatter.formatBitDepth(24), "24-bit")
    }

    func testEmptyWhitespaceAndLongDeviceNames() {
        let emptyName = AudioChainSnapshot(
            deviceName: "   \n\t  ",
            sampleRateHz: 48_000,
            bitDepth: nil,
            channelCount: 2,
            transportKind: .builtIn
        )
        XCTAssertEqual(CoreAudioFormatFormatter.format(emptyName, style: .full), "48 kHz")

        let messyWhitespace = AudioChainSnapshot(
            deviceName: "  USB   DAC \n Pro  ",
            sampleRateHz: 88_200,
            bitDepth: 24,
            channelCount: 2,
            transportKind: .usb
        )
        XCTAssertEqual(CoreAudioFormatFormatter.format(messyWhitespace, style: .full), "USB DAC Pro · 88.2 kHz · 24-bit")

        let veryLongName = AudioChainSnapshot(
            deviceName: "Schiit Modius Unison USB Reference DAC Gen 2",
            sampleRateHz: 192_000,
            bitDepth: 24,
            channelCount: 2,
            transportKind: .usb
        )
        let sanitized = CoreAudioFormatFormatter.sanitizeDeviceName(veryLongName.deviceName, maxLength: 18)
        XCTAssertNotNil(sanitized)
        XCTAssertLessThanOrEqual(sanitized?.count ?? 99, 18)
        XCTAssertTrue(sanitized?.hasSuffix("…") == true)
        XCTAssertFalse(sanitized?.hasSuffix(" …") == true)

        let formattedLong = CoreAudioFormatFormatter.format(veryLongName, style: .full, maxDeviceNameLength: 18)
        XCTAssertTrue(formattedLong.hasSuffix("… · 192 kHz · 24-bit"))
    }

    func testStrictFactualPolicyNeverFabricatesMarketingLabels() {
        let forbiddenTokens = [
            "lossless",
            "hi-res",
            "hires",
            "atmos",
            "dolby",
            "spatial",
            "mqa",
            "studio master"
        ]

        let snapshots: [AudioChainSnapshot] = [
            AudioChainSnapshot(deviceName: "USB DAC", sampleRateHz: 192_000, bitDepth: 24, channelCount: 2, transportKind: .usb),
            AudioChainSnapshot(deviceName: "USB DAC", sampleRateHz: 384_000, bitDepth: 32, channelCount: 2, transportKind: .usb),
            AudioChainSnapshot(deviceName: "AV Receiver", sampleRateHz: 96_000, bitDepth: 24, channelCount: 8, transportKind: .hdmi),
            AudioChainSnapshot(deviceName: "AirPods Max", sampleRateHz: 48_000, bitDepth: nil, channelCount: 2, transportKind: .bluetooth),
            AudioChainSnapshot(deviceName: "HomePod", sampleRateHz: 48_000, bitDepth: nil, channelCount: 6, transportKind: .airPlay)
        ]

        for snapshot in snapshots {
            let outputs = [
                CoreAudioFormatFormatter.format(snapshot, style: .full),
                CoreAudioFormatFormatter.format(snapshot, style: .compact),
                CoreAudioFormatFormatter.accessibilitySummary(for: snapshot)
            ]
            for output in outputs {
                let lowered = output.lowercased()
                for forbidden in forbiddenTokens {
                    XCTAssertFalse(
                        lowered.contains(forbidden),
                        "Output '\(output)' must never fabricate '\(forbidden)'"
                    )
                }
            }
        }
    }

    func testTransportKindFourCCMappingAndSymbols() {
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x626C7565), .bluetooth)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x626C6561), .bluetooth)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x75736220), .usb)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x626C746E), .builtIn)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x68646D69), .hdmi)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x64707274), .hdmi)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x61697270), .airPlay)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x7468756E), .thunderbolt)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x76697274), .virtual)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0x67727570), .virtual)
        XCTAssertEqual(AudioTransportKind.fromCoreAudioTransportType(0), .other)

        XCTAssertEqual(AudioTransportKind.bluetooth.sfSymbolName(deviceName: "Adriel's AirPods Pro"), "airpodspro")
        XCTAssertEqual(AudioTransportKind.bluetooth.sfSymbolName(deviceName: "AirPods Max"), "airpodsmax")
        XCTAssertEqual(AudioTransportKind.bluetooth.sfSymbolName(deviceName: "AirPods"), "airpods")
        XCTAssertEqual(AudioTransportKind.builtIn.sfSymbolName(deviceName: "MacBook Pro Speakers"), "laptopcomputer")
        XCTAssertEqual(AudioTransportKind.usb.sfSymbolName(deviceName: "FiiO K7"), "cable.connector")
        XCTAssertEqual(AudioTransportKind.hdmi.sfSymbolName(deviceName: "LG OLED"), "tv")
        XCTAssertEqual(AudioTransportKind.airPlay.sfSymbolName(deviceName: "Living Room"), "airplayaudio")
        XCTAssertEqual(AudioTransportKind.virtual.sfSymbolName(deviceName: "BlackHole 2ch"), "waveform")
    }

    // MARK: - ClosedLyricsTickerEngine: Eligibility Gating

    func testEligibilityGatingSuppressesWhenDisabledPausedLowPowerFullscreenOrAsleep() {
        let sampleLines = [
            ClosedLyricLineInput(begin: 0, end: 5, text: "Waiting in a car")
        ]

        XCTAssertFalse(ClosedLyricsTickerEngine.isEligible(
            isEnabled: false, isPlaying: true, isLowPowerMode: false, isFullscreen: false, isDisplayAsleep: false
        ))
        XCTAssertFalse(ClosedLyricsTickerEngine.isEligible(
            isEnabled: true, isPlaying: false, isLowPowerMode: false, isFullscreen: false, isDisplayAsleep: false
        ))
        XCTAssertFalse(ClosedLyricsTickerEngine.isEligible(
            isEnabled: true, isPlaying: true, isLowPowerMode: true, isFullscreen: false, isDisplayAsleep: false
        ))
        XCTAssertFalse(ClosedLyricsTickerEngine.isEligible(
            isEnabled: true, isPlaying: true, isLowPowerMode: false, isFullscreen: true, isDisplayAsleep: false
        ))
        XCTAssertFalse(ClosedLyricsTickerEngine.isEligible(
            isEnabled: true, isPlaying: true, isLowPowerMode: false, isFullscreen: false, isDisplayAsleep: true
        ))
        XCTAssertTrue(ClosedLyricsTickerEngine.isEligible(
            isEnabled: true, isPlaying: true, isLowPowerMode: false, isFullscreen: false, isDisplayAsleep: false
        ))

        XCTAssertNil(ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: false, isPlaying: true, elapsed: 1.0, lines: sampleLines
        )))
        XCTAssertNil(ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: false, elapsed: 1.0, lines: sampleLines
        )))
        XCTAssertNil(ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, isLowPowerMode: true, elapsed: 1.0, lines: sampleLines
        )))
        XCTAssertNil(ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, isFullscreen: true, elapsed: 1.0, lines: sampleLines
        )))
        XCTAssertNil(ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, isDisplayAsleep: true, elapsed: 1.0, lines: sampleLines
        )))
        XCTAssertNil(ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 1.0, lines: []
        )))
        XCTAssertNil(ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: .nan, lines: sampleLines
        )))
    }

    // MARK: - ClosedLyricsTickerEngine: Apple Music Word-by-Word Interpolation

    func testAppleMusicWordByWordAndSyllableProgressInterpolation() {
        let words: [ClosedLyricWordInput] = [
            ClosedLyricWordInput(begin: 10.0, end: 11.0, text: "Mid", followedBySpace: false),
            ClosedLyricWordInput(begin: 11.0, end: 12.0, text: "night", followedBySpace: true),
            ClosedLyricWordInput(begin: 12.0, end: 14.0, text: "city", followedBySpace: true),
            ClosedLyricWordInput(begin: 14.0, end: 14.0, text: "glow", followedBySpace: false) // zero-duration edge case
        ]
        let lines = [
            ClosedLyricLineInput(begin: 10.0, end: 15.0, text: "Midnight city glow", words: words)
        ]

        let state = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true,
            isPlaying: true,
            elapsed: 12.5,
            lines: lines
        ))

        XCTAssertNotNil(state)
        XCTAssertEqual(state?.kind, .line)
        XCTAssertEqual(state?.hasWordTiming, true)
        XCTAssertEqual(state?.displayText, "Midnight city glow")
        XCTAssertEqual(state?.isWindowed, false)
        XCTAssertEqual(state?.words.count, 4)

        // Word 0 ("Mid") and Word 1 ("night") are completed.
        XCTAssertEqual(state?.words[0].progress ?? -1, 1.0, accuracy: 0.0001)
        XCTAssertEqual(state?.words[0].followedBySpace, false)
        XCTAssertEqual(state?.words[1].progress ?? -1, 1.0, accuracy: 0.0001)

        // Word 2 ("city", 12.0...14.0) at 12.5 is 25% illuminated.
        XCTAssertEqual(state?.words[2].progress ?? -1, 0.25, accuracy: 0.0001)
        XCTAssertEqual(state?.words[2].isActive, true)

        // Word 3 ("glow", 14.0...14.0) has not started yet.
        XCTAssertEqual(state?.words[3].progress ?? -1, 0.0, accuracy: 0.0001)

        // Zero-duration word at or after its timestamp resolves cleanly to 1.0 without NaN.
        let atZeroDuration = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true,
            isPlaying: true,
            elapsed: 14.1,
            lines: lines
        ))
        XCTAssertEqual(atZeroDuration?.words[3].progress ?? -1, 1.0, accuracy: 0.0001)
    }

    // MARK: - ClosedLyricsTickerEngine: LRCLIB Line-Only Fallback

    func testLRCLIBLineOnlyFallbackSelectionAndProgress() {
        let lines = [
            ClosedLyricLineInput(begin: 1.0, end: nil, text: "First line"),
            ClosedLyricLineInput(begin: 5.0, end: nil, text: "Second line"),
            ClosedLyricLineInput(begin: 9.0, end: nil, text: "Third line")
        ]

        // Short 1s intro (<= 5s) suppresses premature display.
        XCTAssertNil(ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 0.5, lines: lines
        )))

        let atFirst = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 3.0, lines: lines
        ))
        XCTAssertEqual(atFirst?.lineIndex, 0)
        XCTAssertEqual(atFirst?.displayText, "First line")
        XCTAssertEqual(atFirst?.hasWordTiming, false)
        XCTAssertTrue(atFirst?.words.isEmpty == true)
        XCTAssertEqual(atFirst?.lineProgress ?? -1, 0.5, accuracy: 0.0001)

        let atSecond = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 5.0, lines: lines
        ))
        XCTAssertEqual(atSecond?.lineIndex, 1)
        XCTAssertEqual(atSecond?.displayText, "Second line")
        XCTAssertEqual(atSecond?.lineProgress ?? -1, 0.0, accuracy: 0.0001)
    }

    // MARK: - ClosedLyricsTickerEngine: Instrumental Break Detection (> 5s Gap)

    func testInstrumentalBreakDetectedOnlyForGapsStrictlyGreaterThanFiveSeconds() {
        let lines = [
            // Intro > 5s (begins at 8.0s)
            ClosedLyricLineInput(begin: 8.0, end: 11.0, text: "Verse one"),
            // Gap of exactly 5.0s (11.0 -> 16.0): NOT strictly > 5s
            ClosedLyricLineInput(begin: 16.0, end: 19.0, text: "Verse two"),
            // Gap of 7.0s (19.0 -> 26.0): strictly > 5s -> triggers instrumental break
            ClosedLyricLineInput(begin: 26.0, end: 30.0, text: "Chorus")
        ]

        // Long intro (>5s) triggers instrumental break dots.
        let intro = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 4.0, lines: lines
        ))
        XCTAssertEqual(intro?.kind, .instrumentalBreak)
        XCTAssertEqual(intro?.displayText, ClosedLyricsTickerEngine.instrumentalBreakIndicator)
        XCTAssertEqual(intro?.lineIndex, -1)
        XCTAssertEqual(intro?.lineProgress ?? -1, 0.5, accuracy: 0.0001)

        // Exact 5.0s gap does NOT trigger instrumental break.
        let fiveSecondGap = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 13.0, lines: lines
        ))
        XCTAssertEqual(fiveSecondGap?.kind, .line)
        XCTAssertEqual(fiveSecondGap?.displayText, "Verse one")

        // 7.0s gap DOES trigger instrumental break indicator `•••`.
        let sevenSecondGap = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 22.5, lines: lines
        ))
        XCTAssertEqual(sevenSecondGap?.kind, .instrumentalBreak)
        XCTAssertEqual(sevenSecondGap?.displayText, "•••")
        XCTAssertEqual(sevenSecondGap?.lineProgress ?? -1, 0.5, accuracy: 0.0001)

        // Resumes cleanly at chorus start.
        let chorus = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 26.0, lines: lines
        ))
        XCTAssertEqual(chorus?.kind, .line)
        XCTAssertEqual(chorus?.displayText, "Chorus")
    }

    func testLRCLIBLongGapTriggersInstrumentalBreakAfterEstimatedLine() {
        let lines = [
            ClosedLyricLineInput(begin: 10.0, end: nil, text: "Yeah"),
            ClosedLyricLineInput(begin: 30.0, end: nil, text: "Back again")
        ]

        // While singing right after start: shows the lyric line.
        let duringLine = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 10.8, lines: lines
        ))
        XCTAssertEqual(duringLine?.kind, .line)
        XCTAssertEqual(duringLine?.displayText, "Yeah")

        // Deep inside the 20s silent gap: switches cleanly to instrumental break.
        let duringBreak = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 20.0, lines: lines
        ))
        XCTAssertEqual(duringBreak?.kind, .instrumentalBreak)
        XCTAssertEqual(duringBreak?.displayText, "•••")
    }

    // MARK: - ClosedLyricsTickerEngine: Smart Horizontal Windowing

    func testWordTimedLongLineWindowTracksActiveWordWithinMaxCharacters() {
        let phrase = ["Waiting", "in", "a", "car", "waiting", "for", "a", "ride", "in", "the", "dark", "city", "lights"]
        var cursor = 0.0
        let words: [ClosedLyricWordInput] = phrase.enumerated().map { idx, token in
            let w = ClosedLyricWordInput(
                begin: cursor,
                end: cursor + 1.0,
                text: token,
                followedBySpace: idx < phrase.count - 1
            )
            cursor += 1.0
            return w
        }
        let fullText = phrase.joined(separator: " ")
        let lines = [ClosedLyricLineInput(begin: 0.0, end: cursor, text: fullText, words: words)]
        let budget = 24

        // Near start: active word is "Waiting" (index 0) -> leading false, trailing true.
        let early = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 0.4, lines: lines, maxCharacters: budget
        ))
        XCTAssertNotNil(early)
        XCTAssertEqual(early?.isWindowed, true)
        XCTAssertLessThanOrEqual(early?.displayText.count ?? 999, budget)
        XCTAssertEqual(early?.hasLeadingEllipsis, false)
        XCTAssertEqual(early?.hasTrailingEllipsis, true)
        XCTAssertTrue(early?.words.contains(where: { $0.index == 0 && $0.isActive }) == true)

        // Mid-line: active word is "ride" (index 7) -> both edges windowed, active word visible!
        let middle = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 7.5, lines: lines, maxCharacters: budget
        ))
        XCTAssertNotNil(middle)
        XCTAssertEqual(middle?.isWindowed, true)
        XCTAssertLessThanOrEqual(middle?.displayText.count ?? 999, budget)
        XCTAssertEqual(middle?.hasLeadingEllipsis, true)
        XCTAssertEqual(middle?.hasTrailingEllipsis, true)
        XCTAssertTrue(middle?.words.contains(where: { $0.index == 7 && $0.isActive }) == true)

        // End of line: active word is "lights" (index 12) -> leading true, trailing false!
        let late = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 12.6, lines: lines, maxCharacters: budget
        ))
        XCTAssertNotNil(late)
        XCTAssertEqual(late?.isWindowed, true)
        XCTAssertLessThanOrEqual(late?.displayText.count ?? 999, budget)
        XCTAssertEqual(late?.hasLeadingEllipsis, true)
        XCTAssertEqual(late?.hasTrailingEllipsis, false)
        XCTAssertTrue(late?.words.contains(where: { $0.index == 12 && $0.isActive }) == true)
    }

    func testLineOnlyLongLineWindowSlidesAlongWordBoundariesAndHandlesNoSpaceScripts() {
        let longLine = "This is an extraordinarily long synced lyric line that must never collide with macOS menu bar items"
        let lines = [ClosedLyricLineInput(begin: 0.0, end: 10.0, text: longLine)]
        let budget = 26

        let start = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 0.1, lines: lines, maxCharacters: budget
        ))
        XCTAssertEqual(start?.isWindowed, true)
        XCTAssertLessThanOrEqual(start?.displayText.count ?? 999, budget)
        XCTAssertEqual(start?.hasLeadingEllipsis, false)
        XCTAssertEqual(start?.hasTrailingEllipsis, true)

        let end = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 9.8, lines: lines, maxCharacters: budget
        ))
        XCTAssertEqual(end?.isWindowed, true)
        XCTAssertLessThanOrEqual(end?.displayText.count ?? 999, budget)
        XCTAssertEqual(end?.hasLeadingEllipsis, true)
        XCTAssertEqual(end?.hasTrailingEllipsis, false)
        XCTAssertTrue(end?.displayText.contains("items") == true)

        // CJK script without spaces slices cleanly within budget.
        let cjk = "夜に駆ける東京の空の下で光る星をずっと見上げていた"
        let cjkLines = [ClosedLyricLineInput(begin: 0.0, end: 10.0, text: cjk)]
        let cjkState = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
            isEnabled: true, isPlaying: true, elapsed: 5.0, lines: cjkLines, maxCharacters: 10
        ))
        XCTAssertEqual(cjkState?.isWindowed, true)
        XCTAssertLessThanOrEqual(cjkState?.displayText.count ?? 999, 10)
        XCTAssertEqual(cjkState?.hasLeadingEllipsis, true)
        XCTAssertEqual(cjkState?.hasTrailingEllipsis, true)
    }

    func testWordFocalProgressAdvancesMonotonicallyAcrossFullLine() {
        let texts = ["One", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
        let words = texts.enumerated().map { idx, text in
            ClosedLyricWordInput(begin: Double(idx) * 0.5, end: Double(idx + 1) * 0.5, text: text)
        }
        let lines = [ClosedLyricLineInput(begin: 0.0, end: 6.0, text: texts.joined(separator: " "), words: words)]

        var previous = -1.0
        for step in 0...24 {
            let t = Double(step) * 0.25
            let state = ClosedLyricsTickerEngine.evaluate(ClosedLyricsEvaluationInput(
                isEnabled: true, isPlaying: true, elapsed: t, lines: lines, maxCharacters: 22
            ))
            XCTAssertNotNil(state)
            XCTAssertEqual(state?.fullWords.count, texts.count)
            let focal = state?.focalProgress ?? -1.0
            XCTAssertGreaterThanOrEqual(focal, previous)
            XCTAssertGreaterThanOrEqual(focal, 0.0)
            XCTAssertLessThanOrEqual(focal, 1.0)
            previous = focal
        }
        XCTAssertEqual(previous, 1.0, accuracy: 0.001)
    }

    func testHorizontalScrollRatioWordTimedAnchorsStartAndGlidesSmoothly() {
        // Short line never scrolls.
        XCTAssertEqual(
            ClosedLyricsTickerEngine.horizontalScrollRatio(
                focalProgress: 0.5, visibleWidth: 220, contentWidth: 180, isWordTimed: true
            ),
            0.0,
            accuracy: 0.0001
        )
        // Early syllable stays anchored at leading edge.
        XCTAssertEqual(
            ClosedLyricsTickerEngine.horizontalScrollRatio(
                focalProgress: 0.10, visibleWidth: 220, contentWidth: 500, isWordTimed: true
            ),
            0.0,
            accuracy: 0.0001
        )
        // Mid-line glides smoothly between 0 and 1.
        let mid = ClosedLyricsTickerEngine.horizontalScrollRatio(
            focalProgress: 0.55, visibleWidth: 220, contentWidth: 500, isWordTimed: true
        )
        XCTAssertGreaterThan(mid, 0.0)
        XCTAssertLessThan(mid, 1.0)
        // Late syllable settles cleanly at trailing edge.
        XCTAssertEqual(
            ClosedLyricsTickerEngine.horizontalScrollRatio(
                focalProgress: 0.96, visibleWidth: 220, contentWidth: 500, isWordTimed: true
            ),
            1.0,
            accuracy: 0.0001
        )
    }

    func testHorizontalScrollRatioLineOnlyLRCLIBHoldsStartAndEnd() {
        // Start hold
        XCTAssertEqual(
            ClosedLyricsTickerEngine.horizontalScrollRatio(
                focalProgress: 0.0, visibleWidth: 220, contentWidth: 600, isWordTimed: false
            ),
            0.0,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            ClosedLyricsTickerEngine.horizontalScrollRatio(
                focalProgress: 0.12, visibleWidth: 220, contentWidth: 600, isWordTimed: false
            ),
            0.0,
            accuracy: 0.0001
        )
        // Monotonic glide through middle
        let a = ClosedLyricsTickerEngine.horizontalScrollRatio(
            focalProgress: 0.30, visibleWidth: 220, contentWidth: 600, isWordTimed: false
        )
        let b = ClosedLyricsTickerEngine.horizontalScrollRatio(
            focalProgress: 0.50, visibleWidth: 220, contentWidth: 600, isWordTimed: false
        )
        let c = ClosedLyricsTickerEngine.horizontalScrollRatio(
            focalProgress: 0.70, visibleWidth: 220, contentWidth: 600, isWordTimed: false
        )
        XCTAssertGreaterThan(a, 0.0)
        XCTAssertGreaterThan(b, a)
        XCTAssertGreaterThan(c, b)
        XCTAssertLessThan(c, 1.0)
        // End hold
        XCTAssertEqual(
            ClosedLyricsTickerEngine.horizontalScrollRatio(
                focalProgress: 0.88, visibleWidth: 220, contentWidth: 600, isWordTimed: false
            ),
            1.0,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            ClosedLyricsTickerEngine.horizontalScrollRatio(
                focalProgress: 1.0, visibleWidth: 220, contentWidth: 600, isWordTimed: false
            ),
            1.0,
            accuracy: 0.0001
        )
    }
}
