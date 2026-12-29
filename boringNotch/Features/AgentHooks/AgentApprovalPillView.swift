//
//  AgentApprovalPillView.swift
//  boringNotch
//
//  Floating under-notch obsidian approval pill (`NSPanel`, `.nonactivatingPanel`)
//  for actionable local AI agent hook requests (Allow / Deny / Focus IDE).
//  Never uses SkyLight and is strictly suppressed while screen-locked or asleep.
//

import AppKit
import Combine
import Defaults
import SwiftUI

// MARK: - Non-Activating Floating Panel

private final class AgentApprovalPanel: NSPanel {
    private var observers = Set<AnyCancellable>()

    override init(
        contentRect: NSRect,
        styleMask: NSWindow.StyleMask,
        backing: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: styleMask,
            backing: backing,
            defer: flag
        )
        configure()
    }

    private func configure() {
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isMovable = false
        hasShadow = false
        isReleasedWhenClosed = false
        level = .mainMenu + 3
        appearance = NSAppearance(named: .darkAqua)
        collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle
        ]

        updateSharingType()
        Defaults.publisher(.hideFromScreenRecording)
            .sink { [weak self] _ in
                self?.updateSharingType()
            }
            .store(in: &observers)
    }

    private func updateSharingType() {
        sharingType = Defaults[.hideFromScreenRecording] ? .none : .readWrite
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - Panel Controller

@MainActor
final class AgentApprovalPanelController: ObservableObject {
    static let shared = AgentApprovalPanelController()

    private static let preferredWidth: CGFloat = 368
    private static let panelHeight: CGFloat = 148

    private var panel: AgentApprovalPanel?
    private var hideTask: Task<Void, Never>?
    private var coordinatorCancellable: AnyCancellable?

    @Published private(set) var isVisible: Bool = false

    private init() {
        let coordinator = BoringViewCoordinator.shared
        coordinatorCancellable = Publishers.CombineLatest(
            coordinator.$isScreenLocked,
            coordinator.$isDisplayAsleep
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] locked, asleep in
            if locked || asleep {
                self?.hideImmediately()
            }
        }
    }

    /// Synchronizes panel visibility and screen placement with `AgentHooksManager`.
    func syncPresentation(with manager: AgentHooksManager) {
        let coordinator = BoringViewCoordinator.shared
        guard !coordinator.shouldSuspendBackgroundMonitors, manager.hasPendingApproval else {
            dismiss()
            return
        }
        present(manager: manager)
    }

    func hideImmediately() {
        hideTask?.cancel()
        hideTask = nil
        isVisible = false
        panel?.orderOut(nil)
    }

    private func present(manager: AgentHooksManager) {
        guard !BoringViewCoordinator.shared.shouldSuspendBackgroundMonitors else {
            hideImmediately()
            return
        }
        guard let screen = targetScreen() else { return }

        hideTask?.cancel()
        hideTask = nil

        let frame = computeFrame(on: screen)
        let window: AgentApprovalPanel
        if let existing = panel {
            window = existing
        } else {
            let created = AgentApprovalPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            created.contentView = NSHostingView(
                rootView: AgentApprovalPanelHost(manager: manager, controller: self)
            )
            panel = created
            window = created
        }

        window.setFrame(frame, display: true)
        window.orderFrontRegardless()

        if !isVisible {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.96)) {
                isVisible = true
            }
        }
    }

    private func dismiss() {
        guard isVisible || panel?.isVisible == true else { return }
        withAnimation(.easeOut(duration: 0.16)) {
            isVisible = false
        }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard let self, !Task.isCancelled, !self.isVisible else { return }
            self.panel?.orderOut(nil)
        }
    }

    private func targetScreen() -> NSScreen? {
        NSScreen.screen(withUUID: BoringViewCoordinator.shared.selectedScreenUUID)
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private func computeFrame(on screen: NSScreen) -> NSRect {
        let width = min(Self.preferredWidth, max(280, screen.frame.width - 24))
        let height = Self.panelHeight
        let topClearance: CGFloat
        if BoringViewModel.openNotchCount > 0 {
            topClearance = getOpenNotchSize(screenUUID: screen.displayUUID).height + 8
        } else {
            topClearance = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY, 28) + 4
        }
        let originY = max(screen.visibleFrame.minY + 12, screen.frame.maxY - topClearance - height)
        return NSRect(
            x: (screen.frame.midX - width / 2).rounded(),
            y: originY.rounded(),
            width: width,
            height: height
        )
    }
}

// MARK: - Panel Host & Obsidian Approval Pill

private struct AgentApprovalPanelHost: View {
    @ObservedObject var manager: AgentHooksManager
    @ObservedObject var controller: AgentApprovalPanelController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if controller.isVisible, let item = manager.currentRequest {
                AgentApprovalPillView(
                    item: item,
                    queuedCount: max(0, manager.pendingRequests.count - 1),
                    onAllow: { manager.approve(id: item.id) },
                    onDeny: { manager.deny(id: item.id) },
                    onFocusIDE: item.canFocusIDE ? { manager.focusIDE(for: item) } : nil,
                    onPassthrough: { manager.passthrough(id: item.id) }
                )
                .id(item.id)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .scale(scale: 0.94, anchor: .top).combined(with: .opacity),
                            removal: .opacity
                        )
                )
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(
            reduceMotion
                ? .easeOut(duration: 0.14)
                : .spring(response: 0.34, dampingFraction: 0.96),
            value: manager.currentRequest?.id
        )
    }
}

/// Reusable SwiftUI approval pill card rendered inside `AgentApprovalPanelController`
/// (and embeddable cleanly in previews or future notch views).
struct AgentApprovalPillView: View {
    let item: AgentHookPendingItem
    let queuedCount: Int
    let onAllow: () -> Void
    let onDeny: () -> Void
    let onFocusIDE: (() -> Void)?
    let onPassthrough: () -> Void

    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accentColor: Color {
        item.matchedAgentKind?.accentColor ?? Color(red: 0.38, green: 0.78, blue: 1.0)
    }

    private var tickInterval: TimeInterval {
        (reduceMotion || coordinator.isLowPowerMode) ? 1.0 : 0.25
    }

    var body: some View {
        TimelineView(
            .periodic(
                from: item.receivedAt,
                by: tickInterval
            )
        ) { context in
            let now = context.date
            let fraction = item.remainingFraction(at: now)
            let secondsLeft = item.remainingSeconds(at: now)

            VStack(alignment: .leading, spacing: 9) {
                headerRow(secondsLeft: secondsLeft)
                summaryBlock
                progressBar(fraction: fraction)
                actionRow
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(Color.black)
                    .overlay {
                        RoundedRectangle(cornerRadius: 19, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        accentColor.opacity(0.42),
                                        Color.white.opacity(0.12),
                                        Color.white.opacity(0.06)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    }
            }
            .shadow(color: Color.black.opacity(0.5), radius: 14, y: 6)
        }
    }

    private func headerRow(secondsLeft: Int) -> some View {
        HStack(spacing: 7) {
            agentBadge

            Text(item.agentDisplayName)
                .font(.system(size: 12, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(.white)
                .lineLimit(1)

            Text(item.toolLabel)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.10))
                )

            if queuedCount > 0 {
                Text("+\(queuedCount)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule()
                            .fill(accentColor.opacity(0.16))
                    )
            }

            Spacer(minLength: 4)

            Text("\(secondsLeft)s")
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(secondsLeft <= 10 ? Color(red: 0.98, green: 0.72, blue: 0.28) : Color.white.opacity(0.48))
                .accessibilityLabel(Text("\(secondsLeft) seconds remaining before terminal fallback"))

            Button(action: onPassthrough) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(AgentApprovalTactileStyle(reduceMotion: reduceMotion))
            .help("Dismiss to terminal prompt")
            .accessibilityLabel("Dismiss to terminal prompt")
        }
    }

    @ViewBuilder
    private var agentBadge: some View {
        if let kind = item.matchedAgentKind {
            AgentPixelMascot(kind: kind, isWorking: false, isActive: true, pixel: 2.0)
        } else {
            Image(systemName: "terminal.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accentColor)
                .frame(width: 16, height: 16)
        }
    }

    private var summaryBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.summaryText)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.90))
                .lineLimit(2)
                .truncationMode(item.request.filePath != nil ? .middle : .tail)
                .fixedSize(horizontal: false, vertical: true)

            if let project = item.projectDisplayName,
               !item.summaryText.localizedCaseInsensitiveContains(project) {
                Text(project)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.46))
                    .lineLimit(1)
            }
        }
    }

    private func progressBar(fraction: Double) -> some View {
        let barColor: Color = fraction < 0.25
            ? Color(red: 0.98, green: 0.72, blue: 0.28)
            : accentColor.opacity(0.85)

        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.09))
                Capsule()
                    .fill(barColor)
                    .frame(width: max(0, geo.size.width * fraction))
            }
        }
        .frame(height: 2)
    }

    private var actionRow: some View {
        HStack(spacing: 7) {
            Button(action: onDeny) {
                HStack(spacing: 4) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                    Text("Deny")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.45))
                .frame(maxWidth: .infinity)
                .frame(height: 27)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: 0.95, green: 0.26, blue: 0.26).opacity(0.16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color(red: 0.95, green: 0.32, blue: 0.32).opacity(0.32), lineWidth: 0.75)
                        }
                )
            }
            .buttonStyle(AgentApprovalTactileStyle(reduceMotion: reduceMotion))
            .help("Deny this tool request")

            if let onFocusIDE {
                Button(action: onFocusIDE) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Focus IDE")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.86))
                    .frame(maxWidth: .infinity)
                    .frame(height: 27)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.09))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                            }
                    )
                }
                .buttonStyle(AgentApprovalTactileStyle(reduceMotion: reduceMotion))
                .help("Raise the agent's IDE or terminal window")
            }

            Button(action: onAllow) {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                    Text("Allow")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 27)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: 0.24, green: 0.84, blue: 0.56))
                )
            }
            .buttonStyle(AgentApprovalTactileStyle(reduceMotion: reduceMotion))
            .help("Allow this tool request")
        }
    }
}

private struct AgentApprovalTactileStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect((!reduceMotion && configuration.isPressed) ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.82 : 1.0)
            .animation(
                reduceMotion ? nil : .easeOut(duration: configuration.isPressed ? 0.06 : 0.11),
                value: configuration.isPressed
            )
    }
}
