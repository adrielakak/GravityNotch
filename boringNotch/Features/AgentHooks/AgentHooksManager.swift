//
//  AgentHooksManager.swift
//  boringNotch
//
//  Main-actor lifecycle manager for opt-in local AI agent hooks.
//  Owns `AgentHookSocketServer`, reacts to opt-in toggle, screen lock, display sleep,
//  and app termination with strict fail-open semantics, and exposes pending approval items
//  for `AgentApprovalPanelController` and future notch integrations.
//

import AppKit
import Combine
import Defaults
import Foundation
import OSLog
import os

// MARK: - Defaults Keys (Strictly Opt-In)

extension Defaults.Keys {
    /// Strictly opt-in: off by default so no local Unix socket is opened unless enabled by the user.
    static let enableAgentHooks = Key<Bool>("enableAgentHooks", default: false)
    /// Default fail-open passthrough deadline (seconds, server-clamped to 5...120).
    static let agentHookTimeoutSeconds = Key<Double>("agentHookTimeoutSeconds", default: 45)
}

// MARK: - Pending Request Model & Status

struct AgentHookPendingItem: Identifiable, Equatable, Sendable {
    let id: String
    let request: AgentHookRequest
    let receivedAt: Date
    let deadline: Date
    let timeoutSeconds: TimeInterval

    var agentDisplayName: String {
        request.agent
    }

    var matchedAgentKind: AgentKind? {
        let lower = request.agent.lowercased()
        if lower.contains("claude") { return .claudeCode }
        if lower.contains("codex") { return .codex }
        if lower.contains("antigravity") || lower == "agy" { return .antigravity }
        return nil
    }

    var toolLabel: String {
        if let toolName = request.toolName, !toolName.isEmpty {
            return toolName
        }
        switch request.event {
        case .permissionRequest: return "Permission"
        case .preToolUse: return "Tool"
        case .notification: return "Notice"
        case .stop: return "Finished"
        }
    }

    var targetProjectPath: String? {
        request.projectPath ?? request.cwd
    }

    var projectDisplayName: String? {
        guard let path = targetProjectPath, !path.isEmpty else { return nil }
        let name = URL(fileURLWithPath: path).lastPathComponent
        return name.isEmpty ? nil : name
    }

    var summaryText: String {
        if let summary = request.summary, !summary.isEmpty {
            return summary
        }
        if let filePath = request.filePath, !filePath.isEmpty {
            return URL(fileURLWithPath: filePath).lastPathComponent
        }
        if let project = projectDisplayName {
            return project
        }
        return toolLabel
    }

    var canFocusIDE: Bool {
        targetProjectPath != nil || request.filePath != nil
    }

    func remainingFraction(at now: Date) -> Double {
        guard timeoutSeconds > 0 else { return 0 }
        let remaining = deadline.timeIntervalSince(now)
        return min(max(remaining / timeoutSeconds, 0), 1)
    }

    func remainingSeconds(at now: Date) -> Int {
        max(0, Int(ceil(deadline.timeIntervalSince(now))))
    }
}

enum AgentHookServerStatus: Equatable {
    case disabled
    case pausedForLockOrSleep
    case listening(socketPath: String)
    case failed(String)

    var isListening: Bool {
        if case .listening = self { return true }
        return false
    }
}

// MARK: - Manager

@MainActor
final class AgentHooksManager: ObservableObject {
    static let shared = AgentHooksManager()

    private static let logger = Logger(
        subsystem: "theboringteam.boringnotch",
        category: "AgentHooksManager"
    )

    /// Thread-safe lock/sleep mirror read synchronously from the socket server queue
    /// without hopping onto `@MainActor`.
    private let suspendedLock = OSAllocatedUnfairLock<Bool>(initialState: false)

    @Published private(set) var pendingRequests: [AgentHookPendingItem] = []
    @Published private(set) var serverStatus: AgentHookServerStatus = .disabled
    @Published private(set) var lastInformationalEvent: String?

    var currentRequest: AgentHookPendingItem? {
        pendingRequests.first
    }

    var hasPendingApproval: Bool {
        !pendingRequests.isEmpty
    }

    var socketPath: String {
        server?.socketURL.path ?? AgentHookSocketPath.defaultSocketURL().path
    }

    private var server: AgentHookSocketServer?
    private var cancellables = Set<AnyCancellable>()
    private var terminateObserver: NSObjectProtocol?

    private init() {
        syncSuspendedFlag()
        bindObservers()
        reconcileServerState()
    }

    deinit {
        if let terminateObserver {
            NotificationCenter.default.removeObserver(terminateObserver)
        }
        server?.stop(reason: .serverStopped)
    }

    // MARK: - Lifecycle Control

    /// Ensures the shared manager is initialized and reconciled with current Defaults/lock state.
    func startIfEnabled() {
        reconcileServerState()
    }

    /// Explicitly stops the Unix socket server and fails open any waiting requests.
    func stop() {
        teardownServer(reason: .serverStopped, nextStatus: .disabled)
    }

    // MARK: - User Actions

    func approve(id: String, reason: String? = "Approved from GravityNotch") {
        resolveRequest(id: id, decision: .allow, reason: reason)
    }

    func deny(id: String, reason: String? = "Denied from GravityNotch") {
        resolveRequest(id: id, decision: .deny, reason: reason)
    }

    func passthrough(id: String, reason: String? = "Dismissed to terminal") {
        resolveRequest(id: id, decision: .passthrough, reason: reason)
    }

    /// Raises the agent's host IDE or terminal window cleanly without implicitly approving or denying.
    func focusIDE(for item: AgentHookPendingItem) {
        let projectPath = item.targetProjectPath
        let projectName = item.projectDisplayName

        if let kind = item.matchedAgentKind {
            AgentHostAppLauncher.open(
                kind: kind,
                projectPath: projectPath,
                projectName: projectName
            )
            return
        }

        if let filePath = item.request.filePath {
            AgentHostAppLauncher.openFile(
                path: filePath,
                fileName: nil,
                projectPath: projectPath,
                kind: .claudeCode
            )
            return
        }

        if let projectPath {
            // Try raising a matching host via AgentHostAppLauncher first, then fall back to an active IDE/terminal.
            AgentHostAppLauncher.open(
                kind: .claudeCode,
                projectPath: projectPath,
                projectName: projectName
            )
            activateFallbackIDEOrTerminalIfNeeded()
        }
    }

    // MARK: - Private Wiring

    private func bindObservers() {
        let coordinator = BoringViewCoordinator.shared

        Publishers.CombineLatest3(
            Defaults.publisher(.enableAgentHooks).map(\.newValue),
            coordinator.$isScreenLocked,
            coordinator.$isDisplayAsleep
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _, _, _ in
            guard let self else { return }
            self.syncSuspendedFlag()
            self.reconcileServerState()
        }
        .store(in: &cancellables)

        Defaults.publisher(.agentHookTimeoutSeconds, options: [])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, Defaults[.enableAgentHooks],
                      !BoringViewCoordinator.shared.shouldSuspendBackgroundMonitors else { return }
                // Restart listener with updated default timeout when idle; avoid interrupting active approvals.
                if self.pendingRequests.isEmpty {
                    self.teardownServer(reason: .serverStopped, nextStatus: .disabled)
                    self.reconcileServerState()
                }
            }
            .store(in: &cancellables)

        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.teardownServer(reason: .serverStopped, nextStatus: .disabled)
            }
        }
    }

    private func syncSuspendedFlag() {
        let suspended = BoringViewCoordinator.shared.shouldSuspendBackgroundMonitors
        suspendedLock.withLock { $0 = suspended }
    }

    private func reconcileServerState() {
        let enabled = Defaults[.enableAgentHooks]
        let suspended = BoringViewCoordinator.shared.shouldSuspendBackgroundMonitors

        guard enabled else {
            teardownServer(reason: .serverStopped, nextStatus: .disabled)
            return
        }

        guard !suspended else {
            teardownServer(reason: .screenLocked, nextStatus: .pausedForLockOrSleep)
            return
        }

        if let existing = server, existing.isRunning {
            serverStatus = .listening(socketPath: existing.socketURL.path)
            return
        }

        startServer()
    }

    private func startServer() {
        let defaultTimeout = AgentHookSanitizer.clampedTimeoutSeconds(Defaults[.agentHookTimeoutSeconds])
        let lockBox = suspendedLock

        let newServer = AgentHookSocketServer(
            socketURL: AgentHookSocketPath.defaultSocketURL(),
            defaultTimeoutSeconds: defaultTimeout,
            callbackQueue: .main,
            isScreenLockedProvider: {
                lockBox.withLock { $0 }
            },
            onRequest: { [weak self] request, effectiveTimeout in
                Task { @MainActor in
                    self?.handleIncomingRequest(request, effectiveTimeout: effectiveTimeout)
                }
            },
            onRequestClosed: { [weak self] requestID, _ in
                Task { @MainActor in
                    self?.removePendingItem(id: requestID)
                }
            }
        )

        do {
            try newServer.start()
            server = newServer
            serverStatus = .listening(socketPath: newServer.socketURL.path)
            Self.logger.notice("Agent hook socket listening at \(newServer.socketURL.path, privacy: .private)")
        } catch {
            newServer.stop(reason: .serverStopped)
            server = nil
            serverStatus = .failed(error.localizedDescription)
            Self.logger.error("Failed to start agent hook socket: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func teardownServer(reason: AgentHookCloseReason, nextStatus: AgentHookServerStatus) {
        if let activeServer = server {
            activeServer.stop(reason: reason)
            server = nil
        }
        if !pendingRequests.isEmpty {
            pendingRequests.removeAll()
        }
        serverStatus = nextStatus
        AgentApprovalPanelController.shared.syncPresentation(with: self)
    }

    private func handleIncomingRequest(_ request: AgentHookRequest, effectiveTimeout: TimeInterval) {
        // Double-check lock/sleep state on @MainActor in case a state transition raced the callback hop.
        guard Defaults[.enableAgentHooks], !BoringViewCoordinator.shared.shouldSuspendBackgroundMonitors else {
            server?.respondAsync(to: request.id, decision: .passthrough, reason: "screen_locked")
            return
        }

        // Informational events (`Notification`, `Stop`) never block the agent or open an approval pill.
        guard request.event.isActionable else {
            server?.respondAsync(to: request.id, decision: .passthrough, reason: "informational_event")
            let label = [request.agent, request.summary ?? request.event.rawValue]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !label.isEmpty {
                lastInformationalEvent = label
            }
            return
        }

        let now = Date()
        let item = AgentHookPendingItem(
            id: request.id,
            request: request,
            receivedAt: now,
            deadline: now.addingTimeInterval(effectiveTimeout),
            timeoutSeconds: effectiveTimeout
        )

        if let existingIndex = pendingRequests.firstIndex(where: { $0.id == item.id }) {
            pendingRequests[existingIndex] = item
        } else {
            pendingRequests.append(item)
        }

        AgentApprovalPanelController.shared.syncPresentation(with: self)
    }

    private func resolveRequest(id: String, decision: AgentHookDecision, reason: String?) {
        server?.respondAsync(to: id, decision: decision, reason: reason)
        removePendingItem(id: id)
    }

    private func removePendingItem(id: String) {
        guard let index = pendingRequests.firstIndex(where: { $0.id == id }) else { return }
        pendingRequests.remove(at: index)
        AgentApprovalPanelController.shared.syncPresentation(with: self)
    }

    private func activateFallbackIDEOrTerminalIfNeeded() {
        let preferredBundleIDs = [
            "com.google.antigravity-ide",
            "com.todesktop.230313mzl4w4u92", // Cursor
            "com.microsoft.vscode",
            "com.exafunction.windsurf",
            "com.codeium.windsurf",
            "com.mitchellh.ghostty",
            "com.googlecode.iterm2",
            "dev.warp.Warp-Stable",
            "com.apple.Terminal"
        ]
        for bundleID in preferredBundleIDs {
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
                running.activate(options: [])
                return
            }
        }
    }
}
