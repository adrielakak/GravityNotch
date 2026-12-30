//
//  NotchPriorityArbiterTests.swift
//  boringNotchTests
//
//  Exhaustive unit tests for NotchPriorityArbiter: all tiers (T0–T3 + idle),
//  Duo Glance pairings, prioritizeAgentsOverMusic, lock-screen privacy wall,
//  and Low Power Mode / fullscreen gating of closed-notch synced lyrics.
//

import XCTest

final class NotchPriorityArbiterTests: XCTestCase {

    // MARK: - Idle & Global Suppression

    func testDefaultInputResolvesToIdle() {
        let decision = NotchPriorityArbiter.resolve(NotchClosedInput())
        XCTAssertEqual(decision, .idle)
        XCTAssertEqual(decision.tier, .idle)
        XCTAssertEqual(decision.leftWing, .none)
        XCTAssertEqual(decision.rightWing, .none)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
        XCTAssertTrue(decision.isIdle)
        XCTAssertFalse(decision.hasActiveWings)
    }

    func testOpenNotchSuppressesAllClosedActivities() {
        let input = NotchClosedInput(
            isNotchOpen: true,
            hasHardwareHUD: true,
            isAgentAwaitingApproval: true,
            isTimerFinished: true,
            isMusicActive: true,
            closedLyricsEligible: true,
            isAgentActive: true,
            isTimerRunning: true
        )
        XCTAssertEqual(NotchPriorityArbiter.resolve(input), .idle)
    }

    func testHideOnClosedSuppressesAllClosedActivities() {
        let input = NotchClosedInput(
            hideOnClosed: true,
            hasBluetoothLiveActivity: true,
            isAgentAwaitingApproval: true,
            isMusicActive: true,
            isAgentActive: true
        )
        XCTAssertEqual(NotchPriorityArbiter.resolve(input), .idle)
    }

    func testDisplayAsleepSuppressesAllClosedActivities() {
        let input = NotchClosedInput(
            isDisplayAsleep: true,
            hasHardwareHUD: true,
            isTimerFinished: true,
            isMusicActive: true,
            closedLyricsEligible: true
        )
        XCTAssertEqual(NotchPriorityArbiter.resolve(input), .idle)
    }

    // MARK: - T0: Hardware HUD & Transient Overlays

    func testHardwareHUDPreemptsAllLowerTiers() {
        let input = NotchClosedInput(
            hasHardwareHUD: true,
            hasBluetoothLiveActivity: true,
            hasSystemNotification: true,
            isAgentAwaitingApproval: true,
            isTimerFinished: true,
            isMusicActive: true,
            closedLyricsEligible: true,
            isAgentActive: true,
            isTimerRunning: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t0HardwareHUD)
        XCTAssertEqual(decision.leftWing, .hardwareHUD)
        XCTAssertEqual(decision.rightWing, .hardwareHUD)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testBluetoothLiveActivityPreemptsSystemNotificationAndLowerTiers() {
        let input = NotchClosedInput(
            hasBluetoothLiveActivity: true,
            hasSystemNotification: true,
            isAgentAwaitingApproval: true,
            isTimerFinished: true,
            isMusicActive: true,
            isAgentActive: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t0HardwareHUD)
        XCTAssertEqual(decision.leftWing, .bluetoothLiveActivity)
        XCTAssertEqual(decision.rightWing, .bluetoothLiveActivity)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testSystemNotificationPreemptsActionableInterruptsWhenUnlocked() {
        let input = NotchClosedInput(
            hasSystemNotification: true,
            isAgentAwaitingApproval: true,
            isTimerFinished: true,
            isMusicActive: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t0HardwareHUD)
        XCTAssertEqual(decision.leftWing, .systemNotification)
        XCTAssertEqual(decision.rightWing, .systemNotification)
        XCTAssertFalse(decision.isDuoGlance)
    }

    // MARK: - T1: Actionable Interrupts

    func testAgentApprovalPreemptsMusicLyricsAndTimer() {
        let input = NotchClosedInput(
            isAgentAwaitingApproval: true,
            isMusicActive: true,
            closedLyricsEligible: true,
            isAgentActive: true,
            isTimerRunning: true,
            duoGlanceEnabled: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t1ActionableInterrupt)
        XCTAssertEqual(decision.leftWing, .agentMascot)
        XCTAssertEqual(decision.rightWing, .agentApproval)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testTimerFinishedPreemptsMusicAgentAndDuoGlance() {
        let input = NotchClosedInput(
            isTimerFinished: true,
            isMusicActive: true,
            closedLyricsEligible: true,
            isAgentActive: true,
            isTimerRunning: false,
            duoGlanceEnabled: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t1ActionableInterrupt)
        XCTAssertEqual(decision.leftWing, .timerFinished)
        XCTAssertEqual(decision.rightWing, .timerFinished)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testAgentApprovalWinsOverTimerFinishedInT1TieBreak() {
        let input = NotchClosedInput(
            isAgentAwaitingApproval: true,
            isTimerFinished: true,
            isMusicActive: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t1ActionableInterrupt)
        XCTAssertEqual(decision.leftWing, .agentMascot)
        XCTAssertEqual(decision.rightWing, .agentApproval)
    }

    // MARK: - Critical Lock-Screen Privacy Wall

    func testLockScreenSuppressesAgentApprovalAndFallsBackToIdleWithoutMusic() {
        let input = NotchClosedInput(
            isScreenLocked: true,
            isAgentAwaitingApproval: true,
            isAgentActive: true,
            duoGlanceEnabled: true
        )
        XCTAssertEqual(NotchPriorityArbiter.resolve(input), .idle)
    }

    func testLockScreenSuppressesAgentApprovalAndAllowsSafeMediaOnly() {
        let input = NotchClosedInput(
            isScreenLocked: true,
            isAgentAwaitingApproval: true,
            isMusicActive: true,
            closedLyricsEligible: true,
            isAgentActive: true,
            isTimerRunning: true,
            duoGlanceEnabled: true,
            prioritizeAgentsOverMusic: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .albumArt)
        XCTAssertEqual(decision.rightWing, .musicSpectrum)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testLockScreenSuppressesAllDuoGlancePairings() {
        // Music + Agent on lock screen -> lock-safe media only
        let musicAgent = NotchPriorityArbiter.resolve(
            NotchClosedInput(isScreenLocked: true, isMusicActive: true, isAgentActive: true, duoGlanceEnabled: true)
        )
        XCTAssertEqual(musicAgent.tier, .t3AmbientSingle)
        XCTAssertEqual(musicAgent.leftWing, .albumArt)
        XCTAssertEqual(musicAgent.rightWing, .musicSpectrum)
        XCTAssertFalse(musicAgent.isDuoGlance)

        // Music + Timer on lock screen -> lock-safe media only
        let musicTimer = NotchPriorityArbiter.resolve(
            NotchClosedInput(isScreenLocked: true, isMusicActive: true, isTimerRunning: true, duoGlanceEnabled: true)
        )
        XCTAssertEqual(musicTimer.tier, .t3AmbientSingle)
        XCTAssertEqual(musicTimer.leftWing, .albumArt)
        XCTAssertEqual(musicTimer.rightWing, .musicSpectrum)
        XCTAssertFalse(musicTimer.isDuoGlance)

        // Agent + Timer on lock screen -> idle
        let agentTimer = NotchPriorityArbiter.resolve(
            NotchClosedInput(isScreenLocked: true, isAgentActive: true, isTimerRunning: true, duoGlanceEnabled: true)
        )
        XCTAssertEqual(agentTimer, .idle)
    }

    func testLockScreenAllowsHardwareHUDAndBluetoothButSuppressesSystemNotifications() {
        let hud = NotchPriorityArbiter.resolve(
            NotchClosedInput(isScreenLocked: true, hasHardwareHUD: true, isAgentAwaitingApproval: true)
        )
        XCTAssertEqual(hud.tier, .t0HardwareHUD)
        XCTAssertEqual(hud.leftWing, .hardwareHUD)
        XCTAssertEqual(hud.rightWing, .hardwareHUD)

        let bt = NotchPriorityArbiter.resolve(
            NotchClosedInput(isScreenLocked: true, hasBluetoothLiveActivity: true, isAgentAwaitingApproval: true)
        )
        XCTAssertEqual(bt.tier, .t0HardwareHUD)
        XCTAssertEqual(bt.leftWing, .bluetoothLiveActivity)
        XCTAssertEqual(bt.rightWing, .bluetoothLiveActivity)

        let sysNotif = NotchPriorityArbiter.resolve(
            NotchClosedInput(isScreenLocked: true, hasSystemNotification: true, isAgentActive: true)
        )
        XCTAssertEqual(sysNotif, .idle)
    }

    func testLockScreenExhaustivePrivacyInvariant() {
        let bools = [false, true]
        for hud in bools {
            for bt in bools {
                for sys in bools {
                    for approval in bools {
                        for timerDone in bools {
                            for music in bools {
                                for lyrics in bools {
                                    for agent in bools {
                                        for timer in bools {
                                            for duo in bools {
                                                let decision = NotchPriorityArbiter.resolve(
                                                    NotchClosedInput(
                                                        isScreenLocked: true,
                                                        hasHardwareHUD: hud,
                                                        hasBluetoothLiveActivity: bt,
                                                        hasSystemNotification: sys,
                                                        isAgentAwaitingApproval: approval,
                                                        isTimerFinished: timerDone,
                                                        isMusicActive: music,
                                                        closedLyricsEligible: lyrics,
                                                        isAgentActive: agent,
                                                        isTimerRunning: timer,
                                                        duoGlanceEnabled: duo,
                                                        prioritizeAgentsOverMusic: true
                                                    )
                                                )
                                                XCTAssertTrue(decision.leftWing.isLockScreenSafe)
                                                XCTAssertTrue(decision.rightWing.isLockScreenSafe)
                                                XCTAssertFalse(decision.leftWing.isAgentSlot)
                                                XCTAssertFalse(decision.rightWing.isAgentSlot)
                                                XCTAssertFalse(decision.isDuoGlance)
                                                XCTAssertFalse(decision.showsClosedLyricsTicker)
                                                XCTAssertNotEqual(decision.tier, .t1ActionableInterrupt)
                                                XCTAssertNotEqual(decision.tier, .t2DuoGlance)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - T2: Duo Glance Pairings

    func testDuoGlanceMusicAndAgentDefaultPriority() {
        let input = NotchClosedInput(
            isMusicActive: true,
            closedLyricsEligible: false,
            isAgentActive: true,
            duoGlanceEnabled: true,
            prioritizeAgentsOverMusic: false
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .albumArt)
        XCTAssertEqual(decision.rightWing, .musicSpectrum)
        XCTAssertFalse(decision.isDuoGlance)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
    }

    func testClosedLyricsTakePrecedenceOverPassiveAgentWhenMusicPlaying() {
        let input = NotchClosedInput(
            isMusicActive: true,
            closedLyricsEligible: true,
            isAgentActive: true,
            duoGlanceEnabled: true,
            prioritizeAgentsOverMusic: false
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .albumArt)
        XCTAssertEqual(decision.rightWing, .closedLyrics)
        XCTAssertTrue(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testDuoGlanceMusicAndAgentPrioritizingAgentsOverMusic() {
        let input = NotchClosedInput(
            isMusicActive: true,
            closedLyricsEligible: true,
            isAgentActive: true,
            duoGlanceEnabled: true,
            prioritizeAgentsOverMusic: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .agentMascot)
        XCTAssertEqual(decision.rightWing, .agentStatus)
        XCTAssertFalse(decision.isDuoGlance)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
    }

    func testDuoGlanceMusicAndRunningTimer() {
        let input = NotchClosedInput(
            isMusicActive: true,
            closedLyricsEligible: true,
            isTimerRunning: true,
            duoGlanceEnabled: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t2DuoGlance)
        XCTAssertEqual(decision.leftWing, .albumArt)
        XCTAssertEqual(decision.rightWing, .timerCountdown)
        XCTAssertTrue(decision.isDuoGlance)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
    }

    func testDuoGlanceActiveAgentAndRunningTimer() {
        let input = NotchClosedInput(
            isAgentActive: true,
            isTimerRunning: true,
            duoGlanceEnabled: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t2DuoGlance)
        XCTAssertEqual(decision.leftWing, .agentMascot)
        XCTAssertEqual(decision.rightWing, .timerCountdown)
        XCTAssertTrue(decision.isDuoGlance)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
    }

    func testDuoGlanceTripleCoexistenceRespectsPrioritizeAgentsOverMusic() {
        let musicFirst = NotchPriorityArbiter.resolve(
            NotchClosedInput(
                isMusicActive: true,
                isAgentActive: true,
                isTimerRunning: true,
                duoGlanceEnabled: true,
                prioritizeAgentsOverMusic: false
            )
        )
        XCTAssertEqual(musicFirst.tier, .t2DuoGlance)
        XCTAssertEqual(musicFirst.leftWing, .albumArt)
        XCTAssertEqual(musicFirst.rightWing, .timerCountdown)
        XCTAssertTrue(musicFirst.isDuoGlance)

        let agentFirst = NotchPriorityArbiter.resolve(
            NotchClosedInput(
                isMusicActive: true,
                isAgentActive: true,
                isTimerRunning: true,
                duoGlanceEnabled: true,
                prioritizeAgentsOverMusic: true
            )
        )
        XCTAssertEqual(agentFirst.tier, .t2DuoGlance)
        XCTAssertEqual(agentFirst.leftWing, .agentMascot)
        XCTAssertEqual(agentFirst.rightWing, .timerCountdown)
        XCTAssertTrue(agentFirst.isDuoGlance)
    }

    func testDisablingDuoGlanceFallsBackToSingleAmbientSource() {
        let musicWins = NotchPriorityArbiter.resolve(
            NotchClosedInput(
                isMusicActive: true,
                closedLyricsEligible: true,
                isAgentActive: true,
                isTimerRunning: true,
                duoGlanceEnabled: false,
                prioritizeAgentsOverMusic: false
            )
        )
        XCTAssertEqual(musicWins.tier, .t3AmbientSingle)
        XCTAssertEqual(musicWins.leftWing, .albumArt)
        XCTAssertEqual(musicWins.rightWing, .closedLyrics)
        XCTAssertTrue(musicWins.showsClosedLyricsTicker)
        XCTAssertFalse(musicWins.isDuoGlance)

        let agentWins = NotchPriorityArbiter.resolve(
            NotchClosedInput(
                isMusicActive: true,
                closedLyricsEligible: true,
                isAgentActive: true,
                isTimerRunning: true,
                duoGlanceEnabled: false,
                prioritizeAgentsOverMusic: true
            )
        )
        XCTAssertEqual(agentWins.tier, .t3AmbientSingle)
        XCTAssertEqual(agentWins.leftWing, .agentMascot)
        XCTAssertEqual(agentWins.rightWing, .agentStatus)
        XCTAssertFalse(agentWins.showsClosedLyricsTicker)
        XCTAssertFalse(agentWins.isDuoGlance)
    }

    // MARK: - T3: Ambient Single & Closed Lyrics Gating

    func testAmbientMusicWithClosedLyricsEligibleShowsTicker() {
        let input = NotchClosedInput(
            isLowPowerMode: false,
            isFullscreen: false,
            isMusicActive: true,
            closedLyricsEligible: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .albumArt)
        XCTAssertEqual(decision.rightWing, .closedLyrics)
        XCTAssertTrue(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testAmbientMusicWithoutClosedLyricsShowsSpectrum() {
        let input = NotchClosedInput(
            isMusicActive: true,
            closedLyricsEligible: false
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .albumArt)
        XCTAssertEqual(decision.rightWing, .musicSpectrum)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testLowPowerModeSuppressesClosedLyricsAndFallsBackToSpectrum() {
        let input = NotchClosedInput(
            isLowPowerMode: true,
            isFullscreen: false,
            isMusicActive: true,
            closedLyricsEligible: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .albumArt)
        XCTAssertEqual(decision.rightWing, .musicSpectrum)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
    }

    func testFullscreenSuppressesClosedLyricsAndFallsBackToSpectrum() {
        let input = NotchClosedInput(
            isLowPowerMode: false,
            isFullscreen: true,
            isMusicActive: true,
            closedLyricsEligible: true
        )
        let decision = NotchPriorityArbiter.resolve(input)
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .albumArt)
        XCTAssertEqual(decision.rightWing, .musicSpectrum)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
    }

    func testClosedLyricsEligibleWithoutActiveMusicResolvesToIdle() {
        let input = NotchClosedInput(
            isMusicActive: false,
            closedLyricsEligible: true
        )
        XCTAssertEqual(NotchPriorityArbiter.resolve(input), .idle)
    }

    func testAmbientActiveAgentSingle() {
        let decision = NotchPriorityArbiter.resolve(
            NotchClosedInput(isAgentActive: true)
        )
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .agentMascot)
        XCTAssertEqual(decision.rightWing, .agentStatus)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    func testAmbientRunningTimerSingle() {
        let decision = NotchPriorityArbiter.resolve(
            NotchClosedInput(isTimerRunning: true)
        )
        XCTAssertEqual(decision.tier, .t3AmbientSingle)
        XCTAssertEqual(decision.leftWing, .timerCountdown)
        XCTAssertEqual(decision.rightWing, .timerCountdown)
        XCTAssertFalse(decision.showsClosedLyricsTicker)
        XCTAssertFalse(decision.isDuoGlance)
    }

    // MARK: - Determinism

    func testResolveIsPureAndDeterministic() {
        let input = NotchClosedInput(
            isMusicActive: true,
            closedLyricsEligible: true,
            isAgentActive: true,
            duoGlanceEnabled: true,
            prioritizeAgentsOverMusic: true
        )
        let first = NotchPriorityArbiter.resolve(input)
        for _ in 0..<20 {
            XCTAssertEqual(NotchPriorityArbiter.resolve(input), first)
        }
    }
}
