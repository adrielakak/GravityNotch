//
//  DuoGlanceViews.swift
//  boringNotch
//
//  Apple-native closed-notch Duo Glance and T1 Actionable Interrupt wing views,
//  plus Defaults.Keys.enableDuoGlanceMode. Ready for Wave 2B integration into
//  ContentView.swift and NotchLiveStudioView.swift.
//

import Defaults
import SwiftUI

// MARK: - Defaults Keys

extension Defaults.Keys {
    /// Enables pairing two coexisting live activities across closed-notch wings (e.g. Music + Agent or Music + Timer).
    static let enableDuoGlanceMode = Key<Bool>("enableDuoGlanceMode", default: true)
}

// MARK: - Shared Closed-Notch Wing Geometry & Motion Tokens

enum DuoGlanceWingMetrics {
    /// Harmonized critically damped spring (0.94 damping) with instant Reduce Motion fallback.
    static func spring(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? .easeInOut(duration: 0.16)
            : .spring(response: 0.34, dampingFraction: 0.94, blendDuration: 0)
    }

    static func earHeight(for closedHeight: CGFloat) -> CGFloat {
        closedHeight > 0 ? max(28, closedHeight) : 32
    }

    static func iconWingSpan(for closedHeight: CGFloat) -> CGFloat {
        closedHeight > 0 ? max(18, closedHeight - 12) : 20
    }

    static let timerWingWidth: CGFloat = 60
    static let agentHoverWingWidth: CGFloat = 72
    static let interruptPillWingWidth: CGFloat = 78
    /// Exact amber accent matching `NotchTimerManager.accent`, safe to reference from nonisolated default args.
    static let timerAccent = Color(red: 1.0, green: 0.62, blue: 0.04)

    /// Computes wing width for a resolved `NotchWingSlot` so `ContentView` and `NotchLiveStudioView` stay in sync.
    static func wingWidth(
        for slot: NotchWingSlot,
        closedHeight: CGFloat,
        isHovered: Bool = false
    ) -> CGFloat {
        let iconSpan = iconWingSpan(for: closedHeight)
        switch slot {
        case .none:
            return 0
        case .albumArt, .musicSpectrum, .agentMascot:
            return iconSpan
        case .agentStatus:
            return isHovered ? agentHoverWingWidth : iconSpan
        case .timerCountdown:
            return timerWingWidth
        case .agentApproval, .timerFinished:
            return interruptPillWingWidth
        case .closedLyrics:
            return 176
        case .hardwareHUD, .bluetoothLiveActivity, .systemNotification:
            return isHovered ? 112 : max(24, closedHeight - 6)
        }
    }

    /// Total extra horizontal width added to the base notch width for a Duo Glance or Interrupt decision.
    static func additionalChinWidth(
        for decision: NotchClosedDecision,
        closedHeight: CGFloat,
        isHovered: Bool = false
    ) -> CGFloat {
        guard decision.hasActiveWings else { return 0 }
        let left = wingWidth(for: decision.leftWing, closedHeight: closedHeight, isHovered: isHovered)
        let right = wingWidth(for: decision.rightWing, closedHeight: closedHeight, isHovered: isHovered)
        return left + right + 16
    }
}

// MARK: - Duo Glance Timer Wing View

/// Compact closed-notch timer countdown wing designed for Duo Glance pairings (Music + Timer, Agent + Timer).
struct DuoGlanceTimerWingView: View {
    let remainingText: String
    let progress: Double
    let isPaused: Bool
    let isFinished: Bool
    let closedHeight: CGFloat
    var accentColor: Color = DuoGlanceWingMetrics.timerAccent
    var onTap: (() -> Void)? = nil

    static let wingWidth: CGFloat = DuoGlanceWingMetrics.timerWingWidth

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    init(
        remainingText: String,
        progress: Double,
        isPaused: Bool = false,
        isFinished: Bool = false,
        closedHeight: CGFloat,
        accentColor: Color = DuoGlanceWingMetrics.timerAccent,
        onTap: (() -> Void)? = nil
    ) {
        self.remainingText = remainingText
        self.progress = min(1, max(0, progress))
        self.isPaused = isPaused
        self.isFinished = isFinished
        self.closedHeight = closedHeight
        self.accentColor = accentColor
        self.onTap = onTap
    }

    @MainActor
    init(
        timer: NotchTimerManager,
        closedHeight: CGFloat,
        onTap: (() -> Void)? = nil
    ) {
        let fraction: Double
        if timer.phase == .finished {
            fraction = 0
        } else if timer.duration > 0 {
            fraction = min(1, max(0, timer.remaining / timer.duration))
        } else {
            fraction = 0
        }
        self.init(
            remainingText: timer.remainingText,
            progress: fraction,
            isPaused: timer.phase == .paused,
            isFinished: timer.phase == .finished,
            closedHeight: closedHeight,
            accentColor: NotchTimerManager.accent,
            onTap: onTap
        )
    }

    private var earHeight: CGFloat {
        DuoGlanceWingMetrics.earHeight(for: closedHeight)
    }

    private var motionSpring: Animation {
        DuoGlanceWingMetrics.spring(reduceMotion: reduceMotion)
    }

    var body: some View {
        let content = HStack(spacing: 4.5) {
            timerGlyph
            Text(remainingText)
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(accentColor.opacity(isPaused ? 0.58 : 1.0))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: remainingText)
        }
        .padding(.horizontal, 4)
        .frame(width: Self.wingWidth, height: earHeight, alignment: .trailing)
        .opacity(appeared ? 1.0 : 0.0)
        .offset(x: appeared || reduceMotion ? 0 : -4)
        .animation(motionSpring, value: isPaused)
        .animation(motionSpring, value: isFinished)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
        .onAppear {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(motionSpring) {
                    appeared = true
                }
            }
        }

        if let onTap {
            Button(action: onTap) {
                content
            }
            .buttonStyle(DuoGlancePressButtonStyle(reduceMotion: reduceMotion))
        } else {
            content
        }
    }

    @ViewBuilder
    private var timerGlyph: some View {
        if isFinished {
            Image(systemName: "bell.fill")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(accentColor)
                .frame(width: 12, height: 12)
        } else if isPaused {
            Image(systemName: "pause.fill")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(accentColor.opacity(0.62))
                .frame(width: 12, height: 12)
        } else {
            ZStack {
                Circle()
                    .stroke(accentColor.opacity(0.24), lineWidth: 1.7)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.06, progress)))
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .linear(duration: 0.25), value: progress)
            }
            .frame(width: 11.5, height: 11.5)
        }
    }

    private var accessibilityLabelText: String {
        if isFinished {
            return String(localized: "Timer finished")
        }
        if isPaused {
            return String(localized: "Timer paused, \(remainingText) remaining")
        }
        return String(localized: "Timer, \(remainingText) remaining")
    }
}

// MARK: - Duo Glance Agent Wing View

/// Compact closed-notch AI coding agent wing supporting either a left-wing pixel mascot
/// or a right-wing orbital status ring with hover-to-peek phase badge.
struct DuoGlanceAgentWingView: View {
    enum Role: Equatable {
        /// Compact agent pixel mascot for the left closed-notch wing.
        case mascot
        /// Compact orbital progress ring (with hover-to-peek badge) for the right closed-notch wing.
        case status
    }

    let role: Role
    let kind: AgentKind
    let phase: AgentWorkPhase
    let isWorking: Bool
    let isActive: Bool
    let contextPercentage: Double
    let isCompletedPulse: Bool
    let isLowPowerMode: Bool
    let isHovered: Bool
    let closedHeight: CGFloat
    var onTap: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    init(
        role: Role = .status,
        kind: AgentKind,
        phase: AgentWorkPhase,
        isWorking: Bool,
        isActive: Bool,
        contextPercentage: Double,
        isCompletedPulse: Bool = false,
        isLowPowerMode: Bool = false,
        isHovered: Bool = false,
        closedHeight: CGFloat,
        onTap: (() -> Void)? = nil
    ) {
        self.role = role
        self.kind = kind
        self.phase = phase
        self.isWorking = isWorking
        self.isActive = isActive
        self.contextPercentage = max(0, min(100, contextPercentage))
        self.isCompletedPulse = isCompletedPulse
        self.isLowPowerMode = isLowPowerMode
        self.isHovered = isHovered
        self.closedHeight = closedHeight
        self.onTap = onTap
    }

    @MainActor
    init(
        monitor: AntigravityAgentMonitor,
        role: Role = .status,
        closedHeight: CGFloat,
        isHovered: Bool = false,
        isLowPowerMode: Bool = false,
        onTap: (() -> Void)? = nil
    ) {
        let session = monitor.activeSession
        let working = session?.isWorkingNow ?? monitor.isWorkingNow
        self.init(
            role: role,
            kind: monitor.activeKind,
            phase: session?.phase ?? monitor.activePhase,
            isWorking: working,
            isActive: session?.isActive ?? monitor.isActive,
            contextPercentage: monitor.contextPercentage,
            isCompletedPulse: !working && monitor.completedPulseSessionID != nil,
            isLowPowerMode: isLowPowerMode,
            isHovered: isHovered,
            closedHeight: closedHeight,
            onTap: onTap
        )
    }

    private var earHeight: CGFloat {
        DuoGlanceWingMetrics.earHeight(for: closedHeight)
    }

    private var wingSpan: CGFloat {
        DuoGlanceWingMetrics.iconWingSpan(for: closedHeight)
    }

    private var motionSpring: Animation {
        DuoGlanceWingMetrics.spring(reduceMotion: reduceMotion)
    }

    private var ringFraction: Double {
        min(isWorking ? 0.80 : 1.0, max(isWorking ? 0.28 : 0.16, contextPercentage / 100.0))
    }

    private var ringSize: CGFloat {
        min(16.5, max(13.5, wingSpan - 3.5))
    }

    var body: some View {
        let content = Group {
            switch role {
            case .mascot:
                AgentPixelMascot(
                    kind: kind,
                    isWorking: isWorking,
                    isActive: isActive,
                    pixel: 1.4
                )
                .frame(width: wingSpan, height: earHeight, alignment: .center)

            case .status:
                HStack(spacing: 5) {
                    if isHovered {
                        Text(phase.shortBadge)
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .tracking(0.2)
                            .foregroundStyle(.white.opacity(0.86))
                            .lineLimit(1)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .opacity.combined(with: .offset(x: 4))
                            )
                    }

                    DuoGlanceAgentRing(
                        fraction: ringFraction,
                        primaryColor: kind.accentColor,
                        secondaryColor: kind.secondaryAccentColor,
                        isWorking: isWorking,
                        isCompleted: isCompletedPulse && !isWorking,
                        isLowPowerMode: isLowPowerMode,
                        size: ringSize
                    )
                }
                .padding(.trailing, isHovered ? 4 : 0)
                .frame(
                    width: isHovered ? DuoGlanceWingMetrics.agentHoverWingWidth : wingSpan,
                    height: earHeight,
                    alignment: isHovered ? .trailing : .center
                )
                .clipped()
            }
        }
        .opacity(appeared ? 1.0 : 0.0)
        .animation(motionSpring, value: isHovered)
        .animation(motionSpring, value: isWorking)
        .animation(motionSpring, value: isCompletedPulse)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.rawValue), \(phase.localizedTitle)")
        .onAppear {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(motionSpring) {
                    appeared = true
                }
            }
        }

        if let onTap {
            Button(action: onTap) {
                content
            }
            .buttonStyle(DuoGlancePressButtonStyle(reduceMotion: reduceMotion))
        } else {
            content
        }
    }
}

private struct DuoGlanceAgentRing: View {
    let fraction: Double
    let primaryColor: Color
    let secondaryColor: Color
    let isWorking: Bool
    let isCompleted: Bool
    let isLowPowerMode: Bool
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rotationAngle: Double = 0

    private let completedMint = Color(red: 0.06, green: 0.92, blue: 0.67)

    private var shouldSpin: Bool {
        isWorking && !reduceMotion && !isLowPowerMode
    }

    var body: some View {
        ZStack {
            if isCompleted {
                Circle()
                    .stroke(completedMint.opacity(0.65), lineWidth: 1.7)
                Image(systemName: "checkmark")
                    .font(.system(size: max(7, size * 0.48), weight: .bold))
                    .foregroundStyle(completedMint)
            } else {
                Circle()
                    .stroke(primaryColor.opacity(0.22), lineWidth: 1.9)

                Circle()
                    .trim(from: 0, to: CGFloat(max(0.14, min(1.0, fraction))))
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                primaryColor.opacity(0.45),
                                primaryColor,
                                secondaryColor
                            ]),
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 1.9, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90 + (shouldSpin ? rotationAngle : 0)))

                if isWorking {
                    Circle()
                        .fill(secondaryColor)
                        .frame(width: 2.6, height: 2.6)
                        .offset(y: -size / 2)
                        .rotationEffect(.degrees(shouldSpin ? rotationAngle : 0))
                } else {
                    Circle()
                        .fill(primaryColor.opacity(0.85))
                        .frame(width: max(3.0, size * 0.22), height: max(3.0, size * 0.22))
                }
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            updateSpin()
        }
        .onChange(of: shouldSpin) { _, _ in
            updateSpin()
        }
    }

    private func updateSpin() {
        if shouldSpin {
            rotationAngle = 0
            withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) {
                rotationAngle = 360
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                rotationAngle = 0
            }
        }
    }
}

// MARK: - T1 Actionable Interrupt Pill Wing View

/// Compact closed-notch T1 interrupt pill for actionable alerts (AI agent approval or finished timer).
struct NotchInterruptPillWingView: View {
    enum Kind: Equatable {
        /// AI coding agent awaiting user approval or input.
        case agentApproval(
            agentName: String,
            accentColor: Color = AgentKind.claudeCode.accentColor,
            badgeText: String = String(localized: "Approve")
        )
        /// Countdown timer reached zero and is ringing.
        case timerFinished(
            label: String = "0:00",
            accentColor: Color = DuoGlanceWingMetrics.timerAccent
        )
    }

    let kind: Kind
    let closedHeight: CGFloat
    var onAction: (() -> Void)? = nil

    static let wingWidth: CGFloat = DuoGlanceWingMetrics.interruptPillWingWidth

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var earHeight: CGFloat {
        DuoGlanceWingMetrics.earHeight(for: closedHeight)
    }

    private var pillHeight: CGFloat {
        min(22, max(18, earHeight - 8))
    }

    private var motionSpring: Animation {
        DuoGlanceWingMetrics.spring(reduceMotion: reduceMotion)
    }

    private var accent: Color {
        switch kind {
        case .agentApproval(_, let accentColor, _):
            return accentColor
        case .timerFinished(_, let accentColor):
            return accentColor
        }
    }

    private var symbolName: String {
        switch kind {
        case .agentApproval:
            return "checkmark.shield.fill"
        case .timerFinished:
            return "bell.fill"
        }
    }

    private var titleText: String {
        switch kind {
        case .agentApproval(_, _, let badgeText):
            return badgeText
        case .timerFinished(let label, _):
            return label
        }
    }

    private var accessibilityLabelText: String {
        switch kind {
        case .agentApproval(let agentName, _, let badgeText):
            return "\(agentName): \(badgeText)"
        case .timerFinished(let label, _):
            return String(localized: "Timer finished, \(label)")
        }
    }

    var body: some View {
        let pill = HStack(spacing: 4) {
            Image(systemName: symbolName)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(accent)

            Text(titleText)
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.95))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 7)
        .frame(height: pillHeight)
        .background {
            Capsule(style: .continuous)
                .fill(accent.opacity(0.20))
        }
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(accent.opacity(0.52), lineWidth: 0.75)
        }
        .frame(width: Self.wingWidth, height: earHeight, alignment: .trailing)
        .opacity(appeared ? 1.0 : 0.0)
        .scaleEffect(appeared || reduceMotion ? 1.0 : 0.94)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
        .onAppear {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(motionSpring) {
                    appeared = true
                }
            }
        }

        if let onAction {
            Button(action: onAction) {
                pill
            }
            .buttonStyle(DuoGlancePressButtonStyle(reduceMotion: reduceMotion))
        } else {
            pill
        }
    }
}

// MARK: - Instant Tactile Press Feedback

private struct DuoGlancePressButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(
                reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.22, dampingFraction: 0.94),
                value: configuration.isPressed
            )
    }
}
