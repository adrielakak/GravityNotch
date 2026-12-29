//
//  NotchPriorityArbiter.swift
//  boringNotch
//
//  Pure Foundation deterministic priority arbiter for closed-notch live activities
//  and Duo Glance wing allocation. Compiled into both boringNotch and boringNotchTests.
//

import Foundation

/// Strict priority tiers for the closed notch, ordered from highest urgency to idle.
public enum NotchClosedTier: String, Equatable, Hashable, Sendable, CaseIterable {
    /// T0: Transient hardware HUDs (volume, brightness, mic, backlight) and system/Bluetooth banners.
    case t0HardwareHUD
    /// T1: Actionable interrupts requiring prompt attention (AI agent approval, finished timer).
    case t1ActionableInterrupt
    /// T2: Duo Glance mode pairing two coexisting live activities across left and right wings.
    case t2DuoGlance
    /// T3: Single ambient live activity (Music with optional synced lyrics, active Agent, or Timer).
    case t3AmbientSingle
    /// No active closed-notch overlay.
    case idle
}

/// Content assigned to either the left or right closed-notch wing.
public enum NotchWingSlot: String, Equatable, Hashable, Sendable, CaseIterable {
    case none
    case albumArt
    case musicSpectrum
    case closedLyrics
    case agentMascot
    case agentStatus
    case agentApproval
    case timerCountdown
    case timerFinished
    case hardwareHUD
    case bluetoothLiveActivity
    case systemNotification

    /// True if this wing slot exposes local AI coding agent state.
    public var isAgentSlot: Bool {
        switch self {
        case .agentMascot, .agentStatus, .agentApproval:
            return true
        default:
            return false
        }
    }

    /// True if this wing slot is permitted while the macOS session is locked.
    public var isLockScreenSafe: Bool {
        switch self {
        case .none, .albumArt, .musicSpectrum, .hardwareHUD, .bluetoothLiveActivity:
            return true
        case .closedLyrics, .agentMascot, .agentStatus, .agentApproval,
             .timerCountdown, .timerFinished, .systemNotification:
            return false
        }
    }
}

/// Pure snapshot of all signals influencing closed-notch wing arbitration.
public struct NotchClosedInput: Equatable, Hashable, Sendable {
    // MARK: Environment & Privacy Gates
    public var isNotchOpen: Bool
    public var hideOnClosed: Bool
    public var isScreenLocked: Bool
    public var isDisplayAsleep: Bool
    public var isLowPowerMode: Bool
    public var isFullscreen: Bool

    // MARK: T0 — Transient Hardware & System Overlays
    public var hasHardwareHUD: Bool
    public var hasBluetoothLiveActivity: Bool
    public var hasSystemNotification: Bool

    // MARK: T1 — Actionable Interrupts
    public var isAgentAwaitingApproval: Bool
    public var isTimerFinished: Bool

    // MARK: T2 / T3 — Live Activity Sources
    public var isMusicActive: Bool
    public var closedLyricsEligible: Bool
    public var isAgentActive: Bool
    public var isTimerRunning: Bool

    // MARK: User Arbitration Preferences
    public var duoGlanceEnabled: Bool
    public var prioritizeAgentsOverMusic: Bool

    public init(
        isNotchOpen: Bool = false,
        hideOnClosed: Bool = false,
        isScreenLocked: Bool = false,
        isDisplayAsleep: Bool = false,
        isLowPowerMode: Bool = false,
        isFullscreen: Bool = false,
        hasHardwareHUD: Bool = false,
        hasBluetoothLiveActivity: Bool = false,
        hasSystemNotification: Bool = false,
        isAgentAwaitingApproval: Bool = false,
        isTimerFinished: Bool = false,
        isMusicActive: Bool = false,
        closedLyricsEligible: Bool = false,
        isAgentActive: Bool = false,
        isTimerRunning: Bool = false,
        duoGlanceEnabled: Bool = true,
        prioritizeAgentsOverMusic: Bool = false
    ) {
        self.isNotchOpen = isNotchOpen
        self.hideOnClosed = hideOnClosed
        self.isScreenLocked = isScreenLocked
        self.isDisplayAsleep = isDisplayAsleep
        self.isLowPowerMode = isLowPowerMode
        self.isFullscreen = isFullscreen
        self.hasHardwareHUD = hasHardwareHUD
        self.hasBluetoothLiveActivity = hasBluetoothLiveActivity
        self.hasSystemNotification = hasSystemNotification
        self.isAgentAwaitingApproval = isAgentAwaitingApproval
        self.isTimerFinished = isTimerFinished
        self.isMusicActive = isMusicActive
        self.closedLyricsEligible = closedLyricsEligible
        self.isAgentActive = isAgentActive
        self.isTimerRunning = isTimerRunning
        self.duoGlanceEnabled = duoGlanceEnabled
        self.prioritizeAgentsOverMusic = prioritizeAgentsOverMusic
    }
}

/// Deterministic wing allocation emitted by `NotchPriorityArbiter.resolve(_:)`.
public struct NotchClosedDecision: Equatable, Hashable, Sendable {
    public let tier: NotchClosedTier
    public let leftWing: NotchWingSlot
    public let rightWing: NotchWingSlot
    public let showsClosedLyricsTicker: Bool
    public let isDuoGlance: Bool

    public static let idle = NotchClosedDecision(
        tier: .idle,
        leftWing: .none,
        rightWing: .none,
        showsClosedLyricsTicker: false,
        isDuoGlance: false
    )

    public var isIdle: Bool {
        tier == .idle
    }

    public var hasActiveWings: Bool {
        leftWing != .none || rightWing != .none
    }

    public init(
        tier: NotchClosedTier,
        leftWing: NotchWingSlot,
        rightWing: NotchWingSlot,
        showsClosedLyricsTicker: Bool = false,
        isDuoGlance: Bool = false
    ) {
        self.tier = tier
        self.leftWing = leftWing
        self.rightWing = rightWing
        self.showsClosedLyricsTicker = showsClosedLyricsTicker
        self.isDuoGlance = isDuoGlance
    }
}

/// Pure, stateless, deterministic closed-notch priority arbiter.
///
/// Arbitration hierarchy:
/// - **Suppressed / Idle:** Open notch, hidden-on-closed, or asleep display immediately yields `.idle`.
/// - **T0 (Hardware HUD / Transient System & Bluetooth):** Preempts all lower tiers.
///   Hardware HUD > Bluetooth Live Activity > System Notification (suppressed while screen locked).
/// - **Lock-Screen Privacy Wall:** When `isScreenLocked == true`, all agent approval, agent status,
///   system notification, timer, closed-lyrics, and Duo Glance states are suppressed; only lock-safe
///   hardware (T0), basic media playback (T3 `.albumArt` + `.musicSpectrum`), or `.idle` may render.
/// - **T1 (Actionable Interrupt):** Agent awaiting approval/input > Timer finished ringing.
/// - **T2 (Duo Glance Mode):** When `duoGlanceEnabled == true` and `!isScreenLocked` and two or more
///   ambient sources coexist:
///   - Music + Agent + Timer: Left = Album Art (or Agent Mascot if `prioritizeAgentsOverMusic`), Right = Timer Countdown.
///   - Music + Agent: Left = Album Art, Right = Agent Status (or Left = Agent Mascot, Right = Music Spectrum if `prioritizeAgentsOverMusic`).
///   - Music + Timer: Left = Album Art, Right = Timer Countdown.
///   - Agent + Timer: Left = Agent Mascot, Right = Timer Countdown.
/// - **T3 (Ambient Single):** Single active source (or prioritized single source when Duo Glance is disabled):
///   - Active Agent when `prioritizeAgentsOverMusic == true`.
///   - Music + Closed-Notch Synced Lyrics ticker when `closedLyricsEligible && !isLowPowerMode && !isFullscreen`,
///     otherwise Music Album Art + Spectrum.
///   - Active Agent.
///   - Running Timer.
/// - **Idle:** Fallback when no activity is eligible.
public enum NotchPriorityArbiter {
    public static func resolve(_ input: NotchClosedInput) -> NotchClosedDecision {
        if input.isNotchOpen || input.hideOnClosed || input.isDisplayAsleep {
            return .idle
        }

        // MARK: T0 — Transient Hardware HUD & System/Bluetooth Overlays
        if input.hasHardwareHUD {
            return NotchClosedDecision(
                tier: .t0HardwareHUD,
                leftWing: .hardwareHUD,
                rightWing: .hardwareHUD,
                showsClosedLyricsTicker: false,
                isDuoGlance: false
            )
        }

        if input.hasBluetoothLiveActivity {
            return NotchClosedDecision(
                tier: .t0HardwareHUD,
                leftWing: .bluetoothLiveActivity,
                rightWing: .bluetoothLiveActivity,
                showsClosedLyricsTicker: false,
                isDuoGlance: false
            )
        }

        if input.hasSystemNotification && !input.isScreenLocked {
            return NotchClosedDecision(
                tier: .t0HardwareHUD,
                leftWing: .systemNotification,
                rightWing: .systemNotification,
                showsClosedLyricsTicker: false,
                isDuoGlance: false
            )
        }

        // MARK: Critical Lock-Screen Privacy Wall
        if input.isScreenLocked {
            if input.isMusicActive {
                return NotchClosedDecision(
                    tier: .t3AmbientSingle,
                    leftWing: .albumArt,
                    rightWing: .musicSpectrum,
                    showsClosedLyricsTicker: false,
                    isDuoGlance: false
                )
            }
            return .idle
        }

        // MARK: T1 — Actionable Interrupts
        if input.isAgentAwaitingApproval {
            return NotchClosedDecision(
                tier: .t1ActionableInterrupt,
                leftWing: .agentMascot,
                rightWing: .agentApproval,
                showsClosedLyricsTicker: false,
                isDuoGlance: false
            )
        }

        if input.isTimerFinished {
            return NotchClosedDecision(
                tier: .t1ActionableInterrupt,
                leftWing: .timerFinished,
                rightWing: .timerFinished,
                showsClosedLyricsTicker: false,
                isDuoGlance: false
            )
        }

        // MARK: T2 — Duo Glance Mode (synced closed-notch lyrics take precedence over passive background Agent,
        // while still yielding to an actively running Timer so the countdown stays visible)
        let canShowClosedLyrics = input.isMusicActive
            && input.closedLyricsEligible
            && !input.isLowPowerMode
            && !input.isFullscreen
            && !input.isTimerRunning
            && !input.prioritizeAgentsOverMusic

        if canShowClosedLyrics {
            return NotchClosedDecision(
                tier: .t3AmbientSingle,
                leftWing: .albumArt,
                rightWing: .closedLyrics,
                showsClosedLyricsTicker: true,
                isDuoGlance: false
            )
        }

        if input.duoGlanceEnabled {
            if input.isMusicActive && input.isAgentActive && input.isTimerRunning {
                return NotchClosedDecision(
                    tier: .t2DuoGlance,
                    leftWing: input.prioritizeAgentsOverMusic ? .agentMascot : .albumArt,
                    rightWing: .timerCountdown,
                    showsClosedLyricsTicker: false,
                    isDuoGlance: true
                )
            }

            if input.isMusicActive && input.isAgentActive {
                return NotchClosedDecision(
                    tier: .t2DuoGlance,
                    leftWing: input.prioritizeAgentsOverMusic ? .agentMascot : .albumArt,
                    rightWing: input.prioritizeAgentsOverMusic ? .musicSpectrum : .agentStatus,
                    showsClosedLyricsTicker: false,
                    isDuoGlance: true
                )
            }

            if input.isMusicActive && input.isTimerRunning {
                return NotchClosedDecision(
                    tier: .t2DuoGlance,
                    leftWing: .albumArt,
                    rightWing: .timerCountdown,
                    showsClosedLyricsTicker: false,
                    isDuoGlance: true
                )
            }

            if input.isAgentActive && input.isTimerRunning {
                return NotchClosedDecision(
                    tier: .t2DuoGlance,
                    leftWing: .agentMascot,
                    rightWing: .timerCountdown,
                    showsClosedLyricsTicker: false,
                    isDuoGlance: true
                )
            }
        }

        // MARK: T3 — Ambient Single
        if input.isAgentActive && input.prioritizeAgentsOverMusic {
            return NotchClosedDecision(
                tier: .t3AmbientSingle,
                leftWing: .agentMascot,
                rightWing: .agentStatus,
                showsClosedLyricsTicker: false,
                isDuoGlance: false
            )
        }

        if input.isMusicActive {
            let canShowClosedLyrics = input.closedLyricsEligible
                && !input.isLowPowerMode
                && !input.isFullscreen
            return NotchClosedDecision(
                tier: .t3AmbientSingle,
                leftWing: .albumArt,
                rightWing: canShowClosedLyrics ? .closedLyrics : .musicSpectrum,
                showsClosedLyricsTicker: canShowClosedLyrics,
                isDuoGlance: false
            )
        }

        if input.isAgentActive {
            return NotchClosedDecision(
                tier: .t3AmbientSingle,
                leftWing: .agentMascot,
                rightWing: .agentStatus,
                showsClosedLyricsTicker: false,
                isDuoGlance: false
            )
        }

        if input.isTimerRunning {
            return NotchClosedDecision(
                tier: .t3AmbientSingle,
                leftWing: .timerCountdown,
                rightWing: .timerCountdown,
                showsClosedLyricsTicker: false,
                isDuoGlance: false
            )
        }

        return .idle
    }
}
