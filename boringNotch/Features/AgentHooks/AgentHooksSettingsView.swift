//
//  AgentHooksSettingsView.swift
//  boringNotch
//
//  SwiftUI settings controls ready to embed inside Settings -> Modules -> Coding Agents.
//  Provides the opt-in toggle, live Unix socket status, fail-open timeout picker,
//  1-click Claude Code hook installer/uninstaller, and copyable open-protocol snippet.
//

import AppKit
import Defaults
import SwiftUI

struct AgentHooksSettingsView: View {
    @ObservedObject private var manager = AgentHooksManager.shared
    @Default(.enableAgentHooks) private var enableAgentHooks
    @Default(.agentHookTimeoutSeconds) private var agentHookTimeoutSeconds

    @State private var installerStatus: AgentHookInstallStatus = .notInstalled
    @State private var statusFeedback: String?
    @State private var statusFeedbackIsError = false
    @State private var showProtocolSnippet = false
    @State private var copiedSnippet = false
    @State private var copiedSocketPath = false

    private let installer = AgentHookInstaller()
    private let timeoutOptions: [Double] = [15, 30, 45, 60, 90, 120]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Defaults.Toggle(key: .enableAgentHooks) {
                Text("Actionable agent hooks (Allow / Deny pill)")
            }

            Text("Approve or deny local AI tool requests from under the notch. Strictly local over a 0600 Unix socket, and automatically fails open to your terminal if locked, asleep, or closed.")
                .font(.caption)
                .foregroundStyle(.secondary)

            socketStatusRow

            if enableAgentHooks {
                Picker("Auto-passthrough timeout", selection: $agentHookTimeoutSeconds) {
                    ForEach(timeoutOptions, id: \.self) { seconds in
                        Text("\(Int(seconds))s").tag(seconds)
                    }
                }
            }

            Divider()
                .opacity(0.4)

            claudeInstallerBlock

            protocolDisclosure
        }
        .onAppear {
            refreshInstallerStatus()
        }
    }

    // MARK: - Socket Status

    private var socketStatusRow: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 1) {
                Text(statusTitle)
                    .font(.caption.weight(.medium))
                Text(manager.socketPath)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            Button(copiedSocketPath ? "Copied" : "Copy Path") {
                copyToPasteboard(manager.socketPath)
                copiedSocketPath = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.5))
                    copiedSocketPath = false
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var statusDotColor: Color {
        switch manager.serverStatus {
        case .listening:
            return .green
        case .pausedForLockOrSleep:
            return .orange
        case .failed:
            return .red
        case .disabled:
            return .secondary.opacity(0.55)
        }
    }

    private var statusTitle: String {
        switch manager.serverStatus {
        case .listening:
            return String(localized: "Socket listening")
        case .pausedForLockOrSleep:
            return String(localized: "Paused while locked or asleep")
        case .failed(let message):
            return String(localized: "Socket error: \(message)")
        case .disabled:
            return String(localized: "Hooks disabled (0% CPU)")
        }
    }

    // MARK: - Claude Code Installer

    private var claudeInstallerBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Claude Code Integration")
                        .font(.subheadline.weight(.medium))
                    Text(installerStatusSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if installerStatus.isInstalled {
                    Button("Uninstall Hook", role: .destructive) {
                        runUninstall()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    Button(installerActionTitle) {
                        runInstall()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            if let statusFeedback {
                Text(statusFeedback)
                    .font(.caption)
                    .foregroundStyle(statusFeedbackIsError ? Color.red : Color.secondary)
            }
        }
    }

    private var installerStatusSubtitle: String {
        switch installerStatus {
        case .installed:
            return String(localized: "Installed in ~/.claude/settings.json")
        case .notInstalled:
            return String(localized: "Not installed — adds non-destructive hooks with .bak backup")
        case .partiallyInstalled(let reason):
            return reason
        }
    }

    private var installerActionTitle: String {
        if case .partiallyInstalled = installerStatus {
            return String(localized: "Repair Hook")
        }
        return String(localized: "Install Claude Code Hook")
    }

    // MARK: - Open Protocol Snippet

    private var protocolDisclosure: some View {
        DisclosureGroup("Codex / OpenCode / Gemini CLI Protocol", isExpanded: $showProtocolSnippet) {
            VStack(alignment: .leading, spacing: 8) {
                let snippet = AgentHookInstaller.openProtocolExample(socketPath: manager.socketPath)
                Text(snippet)
                    .font(.system(size: 10.5, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )

                HStack {
                    Text("Any local tool can send newline-delimited JSON and receive allow, deny, or passthrough.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button(copiedSnippet ? "Copied" : "Copy Snippet") {
                        copyToPasteboard(snippet)
                        copiedSnippet = true
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.5))
                            copiedSnippet = false
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.top, 4)
        }
        .font(.caption.weight(.medium))
    }

    // MARK: - Actions

    private func refreshInstallerStatus() {
        installerStatus = installer.status()
    }

    private func runInstall() {
        do {
            let result = try installer.install()
            refreshInstallerStatus()
            statusFeedbackIsError = false
            if result.backupURL != nil {
                statusFeedback = String(localized: "Installed gn-agent-hook.py and backed up ~/.claude/settings.json.bak.")
            } else {
                statusFeedback = String(localized: "Installed gn-agent-hook.py and updated ~/.claude/settings.json.")
            }
        } catch {
            refreshInstallerStatus()
            statusFeedbackIsError = true
            statusFeedback = error.localizedDescription
        }
    }

    private func runUninstall() {
        do {
            try installer.uninstall()
            refreshInstallerStatus()
            statusFeedbackIsError = false
            statusFeedback = String(localized: "Removed GravityNotch hook entries. All other Claude Code settings were preserved.")
        } catch {
            refreshInstallerStatus()
            statusFeedbackIsError = true
            statusFeedback = error.localizedDescription
        }
    }

    private func copyToPasteboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
