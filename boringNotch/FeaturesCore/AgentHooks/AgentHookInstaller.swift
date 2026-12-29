//
//  AgentHookInstaller.swift
//  boringNotch
//
//  Pure, testable Claude Code hook installer and uninstaller.
//  - Writes a tiny self-contained Python 3 hook script (`0755`) that exits 0 in <10ms
//    whenever GravityNotch is closed or hooks are disabled (100% fail-open).
//  - Performs non-destructive atomic JSON merges into `~/.claude/settings.json`
//    with a first-edit `.bak` backup, preserving every existing key and user hook.
//

import Darwin
import Foundation

// MARK: - Installer Types

public enum AgentHookInstallStatus: Equatable, Sendable {
    case notInstalled
    case installed
    case partiallyInstalled(reason: String)

    public var isInstalled: Bool {
        if case .installed = self { return true }
        return false
    }
}

public struct AgentHookInstallResult: Equatable, Sendable {
    public let scriptURL: URL
    public let settingsURL: URL
    public let backupURL: URL?

    public init(scriptURL: URL, settingsURL: URL, backupURL: URL?) {
        self.scriptURL = scriptURL
        self.settingsURL = settingsURL
        self.backupURL = backupURL
    }
}

public enum AgentHookInstallerError: Error, LocalizedError, Equatable, Sendable {
    case invalidSettingsJSON(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidSettingsJSON(let path):
            return "Existing settings file is not a valid JSON object: \(path)"
        case .writeFailed(let details):
            return "Failed to update hook configuration: \(details)"
        }
    }
}

// MARK: - Claude Code Hook Installer

/// Installs, inspects, and cleanly uninstalls GravityNotch's Claude Code hook bridge.
/// Parameterized with `settingsURL`, `scriptURL`, and `socketURL` for deterministic temp-dir unit tests.
public struct AgentHookInstaller: Sendable {
    public static let hookScriptFilename = "gn-agent-hook.py"
    public static let registeredEvents: [AgentHookEvent] = [.permissionRequest, .notification, .stop]

    public let settingsURL: URL
    public let scriptURL: URL
    public let socketURL: URL

    public init(
        settingsURL: URL = AgentHookSocketPath.defaultClaudeSettingsURL(),
        scriptURL: URL = AgentHookSocketPath.defaultHookScriptURL(),
        socketURL: URL = AgentHookSocketPath.defaultSocketURL()
    ) {
        self.settingsURL = settingsURL
        self.scriptURL = scriptURL
        self.socketURL = AgentHookSocketPath.resolvedSocketURL(preferred: socketURL)
    }

    public var backupURL: URL {
        settingsURL.appendingPathExtension("bak")
    }

    /// Crisp 5-line open JSON protocol example for Codex CLI, OpenCode, Gemini CLI, or custom tools.
    public static func openProtocolExample(
        socketPath: String = AgentHookSocketPath.defaultSocketURL().path
    ) -> String {
        """
        # Send one newline-terminated JSON request to \(socketPath)
        # Response: {"id":"req-1","decision":"allow"|"deny"|"passthrough"}
        printf '%s\\n' '{"id":"req-1","agent":"Codex CLI","event":"PermissionRequest","toolName":"Bash","summary":"npm test","cwd":"/path/to/repo","timeoutSeconds":45}' \\
          | python3 -c 'import os,socket,sys; s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.sendall(sys.stdin.buffer.read()); print(s.recv(4096).decode().strip())' \\
          '\(socketPath)'
        """
    }

    /// Checks whether both the executable hook script and all Claude Code settings entries are present.
    public func status() -> AgentHookInstallStatus {
        let fm = FileManager.default
        let scriptExists = fm.isExecutableFile(atPath: scriptURL.path)
        let hasAllHooks = hasAllManagedHookEntries()
        let hasAnyHooks = hasAnyManagedHookEntry()

        if scriptExists && hasAllHooks {
            return .installed
        }
        if !scriptExists && !hasAnyHooks {
            return .notInstalled
        }
        if scriptExists {
            return .partiallyInstalled(reason: "Hook script exists, but settings.json is missing GravityNotch entries.")
        }
        return .partiallyInstalled(reason: "settings.json references GravityNotch, but gn-agent-hook.py is missing.")
    }

    /// Installs the `0755` Python 3 hook script and atomically merges GravityNotch's hook entries
    /// into `settingsURL`, preserving all unrelated keys and user hooks.
    @discardableResult
    public func install() throws -> AgentHookInstallResult {
        try writeHookScript()

        var rootObject = try loadSettingsObjectOrEmpty()
        let createdBackup = try createBackupIfNeeded()

        var hooksMap = (rootObject["hooks"] as? [String: Any]) ?? [:]
        for event in Self.registeredEvents {
            let existingGroups = (hooksMap[event.rawValue] as? [[String: Any]]) ?? []
            var cleanedGroups = removeManagedEntries(from: existingGroups)
            cleanedGroups.append(makeManagedHookGroup(for: event))
            hooksMap[event.rawValue] = cleanedGroups
        }
        rootObject["hooks"] = hooksMap

        try writeSettingsAtomically(rootObject)

        return AgentHookInstallResult(
            scriptURL: scriptURL,
            settingsURL: settingsURL,
            backupURL: createdBackup ? backupURL : nil
        )
    }

    /// Removes ONLY GravityNotch's hook entries from `settingsURL` and deletes `scriptURL`.
    /// All unrelated keys, user hooks, and `.bak` files remain untouched.
    public func uninstall() throws {
        let fm = FileManager.default

        if fm.fileExists(atPath: settingsURL.path) {
            var rootObject = try loadSettingsObjectOrEmpty()
            if var hooksMap = rootObject["hooks"] as? [String: Any] {
                var modified = false
                for key in Array(hooksMap.keys) {
                    guard let groups = hooksMap[key] as? [[String: Any]] else { continue }
                    let filtered = removeManagedEntries(from: groups)
                    if filtered.count != groups.count || groupsContainedManagedInnerHook(groups) {
                        modified = true
                        if filtered.isEmpty {
                            hooksMap.removeValue(forKey: key)
                        } else {
                            hooksMap[key] = filtered
                        }
                    }
                }
                if modified {
                    if hooksMap.isEmpty {
                        rootObject.removeValue(forKey: "hooks")
                    } else {
                        rootObject["hooks"] = hooksMap
                    }
                    try writeSettingsAtomically(rootObject)
                }
            }
        }

        if fm.fileExists(atPath: scriptURL.path) {
            try fm.removeItem(at: scriptURL)
        }
    }

    // MARK: - Hook Script Generation

    /// Self-contained Python 3 bridge (`0755`).
    /// Checks socket existence before importing anything heavy or reading stdin so
    /// when GravityNotch is closed it exits 0 in <10ms with empty output (100% fail-open).
    public func renderHookScript() -> String {
        let escapedPrimary = Self.pythonStringLiteral(socketURL.path)
        let escapedFallback = Self.pythonStringLiteral(AgentHookSocketPath.fallbackSocketURL().path)

        return """
        #!/usr/bin/env python3
        \"\"\"GravityNotch local AI agent hook bridge (100% local, fail-open).\"\"\"
        import os
        import sys

        PRIMARY_SOCK = \(escapedPrimary)
        FALLBACK_SOCK = \(escapedFallback)

        def resolve_socket():
            override = os.environ.get("GRAVITYNOTCH_AGENT_SOCK", "").strip()
            if override:
                return override if os.path.exists(override) else None
            if os.path.exists(PRIMARY_SOCK):
                return PRIMARY_SOCK
            if os.path.exists(FALLBACK_SOCK):
                return FALLBACK_SOCK
            return None

        SOCK_PATH = resolve_socket()
        if not SOCK_PATH:
            sys.exit(0)

        import json
        import socket
        import time

        def parse_event_arg(argv):
            for idx, arg in enumerate(argv):
                if arg == "--event" and idx + 1 < len(argv):
                    return argv[idx + 1]
                if arg.startswith("--event="):
                    return arg.split("=", 1)[1]
            return None

        def extract_summary(tool_name, tool_input, payload):
            if isinstance(tool_input, dict):
                for key in ("command", "cmd", "file_path", "path", "pattern", "url", "query", "description"):
                    val = tool_input.get(key)
                    if isinstance(val, str) and val.strip():
                        return val.strip()[:240]
                for val in tool_input.values():
                    if isinstance(val, str) and val.strip():
                        return val.strip()[:240]
            for key in ("message", "title", "reason", "notification_type"):
                val = payload.get(key)
                if isinstance(val, str) and val.strip():
                    return val.strip()[:240]
            return tool_name or ""

        def extract_file_path(tool_input):
            if not isinstance(tool_input, dict):
                return None
            for key in ("file_path", "path", "notebook_path", "target_file"):
                val = tool_input.get(key)
                if isinstance(val, str) and val.strip():
                    return val.strip()
            return None

        def main():
            raw_stdin = sys.stdin.read(262144)
            payload = {}
            if raw_stdin.strip():
                try:
                    parsed = json.loads(raw_stdin)
                    if isinstance(parsed, dict):
                        payload = parsed
                except Exception:
                    return

            event = payload.get("hook_event_name") or parse_event_arg(sys.argv[1:]) or "PermissionRequest"
            tool_name = payload.get("tool_name")
            tool_input = payload.get("tool_input")
            cwd = payload.get("cwd") or os.getcwd()
            file_path = extract_file_path(tool_input)
            summary = extract_summary(tool_name, tool_input, payload)
            is_informational = event in ("Notification", "Stop")
            req_id = f"cc-{os.getpid()}-{int(time.time() * 1000)}"

            request_obj = {
                "id": req_id,
                "agent": "Claude Code",
                "event": event,
                "toolName": tool_name,
                "summary": summary,
                "filePath": file_path,
                "projectPath": cwd,
                "cwd": cwd,
            }
            if is_informational:
                request_obj["timeoutSeconds"] = 10.0

            sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            try:
                sock.settimeout(1.5)
                sock.connect(SOCK_PATH)
                sock.sendall((json.dumps(request_obj, separators=(",", ":")) + "\\n").encode("utf-8"))
                sock.settimeout(10.0 if is_informational else 125.0)

                chunks = []
                total = 0
                while total < 65536:
                    data = sock.recv(4096)
                    if not data:
                        break
                    chunks.append(data)
                    total += len(data)
                    if b"\\n" in data:
                        break
            except Exception:
                return
            finally:
                try:
                    sock.close()
                except Exception:
                    pass

            raw_response = b"".join(chunks).split(b"\\n", 1)[0].decode("utf-8", errors="ignore").strip()
            if not raw_response:
                return

            try:
                response = json.loads(raw_response)
            except Exception:
                return

            decision = response.get("decision")
            reason = response.get("reason")
            if decision not in ("allow", "deny"):
                return

            if event == "PermissionRequest":
                decision_obj = {"behavior": decision}
                if decision == "deny":
                    decision_obj["message"] = reason or "Denied from GravityNotch."
                output = {
                    "hookSpecificOutput": {
                        "hookEventName": "PermissionRequest",
                        "decision": decision_obj,
                    }
                }
                sys.stdout.write(json.dumps(output, separators=(",", ":")) + "\\n")
            elif event == "PreToolUse":
                output = {
                    "hookSpecificOutput": {
                        "hookEventName": "PreToolUse",
                        "permissionDecision": decision,
                        "permissionDecisionReason": reason or (
                            "Approved from GravityNotch." if decision == "allow" else "Denied from GravityNotch."
                        ),
                    }
                }
                sys.stdout.write(json.dumps(output, separators=(",", ":")) + "\\n")

        if __name__ == "__main__":
            try:
                main()
            except Exception:
                pass
            sys.exit(0)
        """
    }

    // MARK: - Private JSON & File Helpers

    private func writeHookScript() throws {
        let fm = FileManager.default
        let dir = scriptURL.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
            guard let data = renderHookScript().data(using: .utf8) else {
                throw AgentHookInstallerError.writeFailed("Unable to encode hook script as UTF-8")
            }
            try data.write(to: scriptURL, options: [.atomic])
            _ = Darwin.chmod(scriptURL.path, 0o755)
        } catch let error as AgentHookInstallerError {
            throw error
        } catch {
            throw AgentHookInstallerError.writeFailed(error.localizedDescription)
        }
    }

    private func loadSettingsObjectOrEmpty() throws -> [String: Any] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: settingsURL.path) else {
            return [:]
        }
        let data: Data
        do {
            data = try Data(contentsOf: settingsURL)
        } catch {
            throw AgentHookInstallerError.writeFailed(error.localizedDescription)
        }
        if data.isEmpty {
            return [:]
        }
        guard let parsed = try? JSONSerialization.jsonObject(with: data, options: []),
              let dict = parsed as? [String: Any] else {
            throw AgentHookInstallerError.invalidSettingsJSON(settingsURL.path)
        }
        return dict
    }

    private func createBackupIfNeeded() throws -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: settingsURL.path),
              !fm.fileExists(atPath: backupURL.path) else {
            return false
        }
        do {
            try fm.copyItem(at: settingsURL, to: backupURL)
            return true
        } catch {
            throw AgentHookInstallerError.writeFailed("Could not create backup: \(error.localizedDescription)")
        }
    }

    private func writeSettingsAtomically(_ object: [String: Any]) throws {
        let fm = FileManager.default
        let dir = settingsURL.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
            let data = try JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )
            var withNewline = data
            withNewline.append(0x0A)
            try withNewline.write(to: settingsURL, options: [.atomic])
        } catch {
            throw AgentHookInstallerError.writeFailed(error.localizedDescription)
        }
    }

    private func makeManagedHookGroup(for event: AgentHookEvent) -> [String: Any] {
        let command = "python3 \(Self.shellSingleQuote(scriptURL.path)) --event \(event.rawValue)"
        let timeout = event.isActionable ? 125 : 10
        return [
            "matcher": "",
            "hooks": [
                [
                    "type": "command",
                    "command": command,
                    "timeout": timeout
                ]
            ]
        ]
    }

    private func hasAllManagedHookEntries() -> Bool {
        guard let rootObject = try? loadSettingsObjectOrEmpty(),
              let hooksMap = rootObject["hooks"] as? [String: Any] else {
            return false
        }
        for event in Self.registeredEvents {
            guard let groups = hooksMap[event.rawValue] as? [[String: Any]],
                  groupsContainedManagedInnerHook(groups) else {
                return false
            }
        }
        return true
    }

    private func hasAnyManagedHookEntry() -> Bool {
        guard let rootObject = try? loadSettingsObjectOrEmpty(),
              let hooksMap = rootObject["hooks"] as? [String: Any] else {
            return false
        }
        for value in hooksMap.values {
            if let groups = value as? [[String: Any]],
               groupsContainedManagedInnerHook(groups) {
                return true
            }
        }
        return false
    }

    private func groupsContainedManagedInnerHook(_ groups: [[String: Any]]) -> Bool {
        for group in groups {
            if let innerHooks = group["hooks"] as? [[String: Any]],
               innerHooks.contains(where: isManagedHookItem(_:)) {
                return true
            }
            if isManagedHookItem(group) {
                return true
            }
        }
        return false
    }

    private func removeManagedEntries(from groups: [[String: Any]]) -> [[String: Any]] {
        var result: [[String: Any]] = []
        result.reserveCapacity(groups.count)

        for var group in groups {
            if let innerHooks = group["hooks"] as? [[String: Any]] {
                let remaining = innerHooks.filter { !isManagedHookItem($0) }
                if !remaining.isEmpty {
                    group["hooks"] = remaining
                    result.append(group)
                }
            } else if !isManagedHookItem(group) {
                result.append(group)
            }
        }
        return result
    }

    private func isManagedHookItem(_ item: [String: Any]) -> Bool {
        guard let command = item["command"] as? String else { return false }
        return command.contains(scriptURL.path) || command.contains(Self.hookScriptFilename)
    }

    private static func shellSingleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func pythonStringLiteral(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
        return "\"\(escaped)\""
    }
}
