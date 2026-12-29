//
//  AgentHookProtocol.swift
//  boringNotch
//
//  Pure-Foundation protocol types, input sanitization, timeout clamping,
//  and socket path resolution for GravityNotch's local AI agent hooks.
//

import Darwin
import Foundation

// MARK: - Event Types

/// Lifecycle events accepted by GravityNotch's local Unix-socket hook protocol.
public enum AgentHookEvent: String, Codable, Sendable, CaseIterable, Equatable {
    case preToolUse = "PreToolUse"
    case permissionRequest = "PermissionRequest"
    case notification = "Notification"
    case stop = "Stop"

    /// Only tool-approval events pause for a user Allow/Deny decision.
    /// Informational events (`Notification`, `Stop`) always receive immediate passthrough.
    public var isActionable: Bool {
        switch self {
        case .preToolUse, .permissionRequest:
            return true
        case .notification, .stop:
            return false
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")

        switch normalized {
        case "pretooluse":
            self = .preToolUse
        case "permissionrequest":
            self = .permissionRequest
        case "notification":
            self = .notification
        case "stop":
            self = .stop
        default:
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported AgentHookEvent: \(raw)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: - Decision & Response

/// Decision sent back to the waiting local CLI agent hook.
public enum AgentHookDecision: String, Codable, Sendable, Equatable {
    case allow
    case deny
    case passthrough
}

/// JSON response returned over the Unix domain socket for a single hook request.
public struct AgentHookResponse: Codable, Sendable, Equatable {
    public let id: String
    public let decision: AgentHookDecision
    public let reason: String?

    public init(id: String, decision: AgentHookDecision, reason: String? = nil) {
        self.id = AgentHookSanitizer.sanitizeText(id, maxLength: AgentHookSanitizer.maxIDLength)
        self.decision = decision
        if let reason {
            let cleaned = AgentHookSanitizer.sanitizeText(reason, maxLength: AgentHookSanitizer.maxReasonLength)
            self.reason = cleaned.isEmpty ? nil : cleaned
        } else {
            self.reason = nil
        }
    }
}

// MARK: - Request

/// JSON request payload submitted by a local AI coding agent hook over the Unix domain socket.
public struct AgentHookRequest: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let agent: String
    public let event: AgentHookEvent
    public let toolName: String?
    public let summary: String?
    public let filePath: String?
    public let projectPath: String?
    public let cwd: String?
    public let timeoutSeconds: Double?

    public init(
        id: String = UUID().uuidString,
        agent: String,
        event: AgentHookEvent,
        toolName: String? = nil,
        summary: String? = nil,
        filePath: String? = nil,
        projectPath: String? = nil,
        cwd: String? = nil,
        timeoutSeconds: Double? = nil
    ) {
        self.id = id
        self.agent = agent
        self.event = event
        self.toolName = toolName
        self.summary = summary
        self.filePath = filePath
        self.projectPath = projectPath
        self.cwd = cwd
        self.timeoutSeconds = timeoutSeconds
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case agent
        case event
        case toolName
        case toolNameSnake = "tool_name"
        case summary
        case filePath
        case filePathSnake = "file_path"
        case projectPath
        case projectPathSnake = "project_path"
        case cwd
        case timeoutSeconds
        case timeoutSecondsSnake = "timeout_seconds"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedID = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        let decodedAgent = try container.decodeIfPresent(String.self, forKey: .agent) ?? "Agent"
        let decodedEvent = try container.decode(AgentHookEvent.self, forKey: .event)
        let decodedToolName = try container.decodeIfPresent(String.self, forKey: .toolName)
            ?? container.decodeIfPresent(String.self, forKey: .toolNameSnake)
        let decodedSummary = try container.decodeIfPresent(String.self, forKey: .summary)
        let decodedFilePath = try container.decodeIfPresent(String.self, forKey: .filePath)
            ?? container.decodeIfPresent(String.self, forKey: .filePathSnake)
        let decodedProjectPath = try container.decodeIfPresent(String.self, forKey: .projectPath)
            ?? container.decodeIfPresent(String.self, forKey: .projectPathSnake)
        let decodedCwd = try container.decodeIfPresent(String.self, forKey: .cwd)
        let decodedTimeout = try container.decodeIfPresent(Double.self, forKey: .timeoutSeconds)
            ?? container.decodeIfPresent(Double.self, forKey: .timeoutSecondsSnake)

        self.init(
            id: decodedID,
            agent: decodedAgent,
            event: decodedEvent,
            toolName: decodedToolName,
            summary: decodedSummary,
            filePath: decodedFilePath,
            projectPath: decodedProjectPath,
            cwd: decodedCwd,
            timeoutSeconds: decodedTimeout
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(agent, forKey: .agent)
        try container.encode(event, forKey: .event)
        try container.encodeIfPresent(toolName, forKey: .toolName)
        try container.encodeIfPresent(summary, forKey: .summary)
        try container.encodeIfPresent(filePath, forKey: .filePath)
        try container.encodeIfPresent(projectPath, forKey: .projectPath)
        try container.encodeIfPresent(cwd, forKey: .cwd)
        try container.encodeIfPresent(timeoutSeconds, forKey: .timeoutSeconds)
    }

    /// Returns a display-safe copy with all control characters, ANSI escape codes,
    /// and bidirectional overrides stripped and every field length-bounded.
    public func sanitized() -> AgentHookRequest {
        let cleanID = AgentHookSanitizer.sanitizeText(id, maxLength: AgentHookSanitizer.maxIDLength)
        let cleanAgent = AgentHookSanitizer.sanitizeText(agent, maxLength: AgentHookSanitizer.maxAgentLength)
        let cleanTool = toolName.flatMap {
            let value = AgentHookSanitizer.sanitizeText($0, maxLength: AgentHookSanitizer.maxToolNameLength)
            return value.isEmpty ? nil : value
        }
        let cleanSummary = summary.flatMap {
            let value = AgentHookSanitizer.sanitizeText($0, maxLength: AgentHookSanitizer.maxSummaryLength)
            return value.isEmpty ? nil : value
        }
        let cleanFilePath = AgentHookSanitizer.sanitizePath(filePath)
        let cleanProjectPath = AgentHookSanitizer.sanitizePath(projectPath)
        let cleanCwd = AgentHookSanitizer.sanitizePath(cwd)
        let cleanTimeout: Double? = timeoutSeconds.flatMap { $0.isFinite ? $0 : nil }

        return AgentHookRequest(
            id: cleanID.isEmpty ? UUID().uuidString : cleanID,
            agent: cleanAgent.isEmpty ? "Agent" : cleanAgent,
            event: event,
            toolName: cleanTool,
            summary: cleanSummary,
            filePath: cleanFilePath,
            projectPath: cleanProjectPath,
            cwd: cleanCwd,
            timeoutSeconds: cleanTimeout
        )
    }
}

// MARK: - Sanitizer & Timeout Clamping

/// Pure input sanitization and bounds enforcement for untrusted hook payloads.
/// Untrusted strings are never passed to any shell or command interpreter.
public enum AgentHookSanitizer {
    public static let maxIDLength = 128
    public static let maxAgentLength = 48
    public static let maxToolNameLength = 64
    public static let maxSummaryLength = 240
    public static let maxPathLength = 1024
    public static let maxReasonLength = 200

    public static let minimumTimeoutSeconds: TimeInterval = 5
    public static let maximumTimeoutSeconds: TimeInterval = 120
    public static let defaultTimeoutSeconds: TimeInterval = 45

    private static let ansiEscapeRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\x1B(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\))"#
    )

    private static let bidiOverrideScalars: Set<UInt32> = [
        0x061C, // Arabic Letter Mark
        0x200E, 0x200F, // LRM, RLM
        0x202A, 0x202B, 0x202C, 0x202D, 0x202E, // LRE..RLO
        0x2066, 0x2067, 0x2068, 0x2069 // LRI..PDI
    ]

    /// Strips ANSI sequences, control characters, and Unicode bidi overrides, collapses
    /// whitespace to single spaces, and truncates safely to `maxLength` characters.
    public static func sanitizeText(_ raw: String, maxLength: Int) -> String {
        guard maxLength > 0, !raw.isEmpty else { return "" }

        let withoutANSI: String
        if let regex = ansiEscapeRegex, raw.contains("\u{001B}") {
            let range = NSRange(raw.startIndex..., in: raw)
            withoutANSI = regex.stringByReplacingMatches(in: raw, options: [], range: range, withTemplate: "")
        } else {
            withoutANSI = raw
        }

        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(min(withoutANSI.unicodeScalars.count, maxLength + 4))
        var lastWasSpace = true

        for scalar in withoutANSI.unicodeScalars {
            let value = scalar.value
            if bidiOverrideScalars.contains(value) {
                continue
            }
            if scalar == "\n" || scalar == "\r" || scalar == "\t" || CharacterSet.whitespacesAndNewlines.contains(scalar) {
                if !lastWasSpace {
                    scalars.append(" ")
                    lastWasSpace = true
                }
                continue
            }
            if CharacterSet.controlCharacters.contains(scalar) || value == 0x7F || value == 0x00 {
                continue
            }
            scalars.append(scalar)
            lastWasSpace = false
        }

        let cleaned = String(scalars).trimmingCharacters(in: .whitespaces)
        guard cleaned.count > maxLength else { return cleaned }
        if maxLength == 1 {
            return String(cleaned.prefix(1))
        }
        return String(cleaned.prefix(maxLength - 1)) + "…"
    }

    /// Validates and strips control/bidi characters from a local filesystem path.
    /// Rejects strings containing NUL bytes, empty results, or paths longer than `maxPathLength`.
    public static func sanitizePath(_ raw: String?, maxLength: Int = maxPathLength) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        guard !raw.unicodeScalars.contains(where: { $0.value == 0 }) else { return nil }

        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(min(raw.unicodeScalars.count, maxLength))

        for scalar in raw.unicodeScalars {
            let value = scalar.value
            if bidiOverrideScalars.contains(value) || CharacterSet.controlCharacters.contains(scalar) || value == 0x7F {
                continue
            }
            scalars.append(scalar)
        }

        let cleaned = String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count <= maxLength else { return nil }
        return cleaned
    }

    /// Clamps a requested timeout into `[minimum, maximum]` (production default `[5, 120]`).
    public static func clampedTimeoutSeconds(
        _ requested: Double?,
        defaultTimeout: TimeInterval = defaultTimeoutSeconds,
        minimum: TimeInterval = minimumTimeoutSeconds,
        maximum: TimeInterval = maximumTimeoutSeconds
    ) -> TimeInterval {
        let low = max(0.05, minimum)
        let high = max(low, maximum)
        let candidate: TimeInterval
        if let requested, requested.isFinite {
            candidate = requested
        } else if defaultTimeout.isFinite {
            candidate = defaultTimeout
        } else {
            candidate = defaultTimeoutSeconds
        }
        return min(max(candidate, low), high)
    }
}

// MARK: - Socket & Script Paths

/// Canonical local paths for GravityNotch's Unix domain socket and Claude Code hook bridge.
public enum AgentHookSocketPath {
    /// Darwin `sockaddr_un.sun_path` holds 104 bytes including the trailing NUL byte.
    public static let maxSunPathUTF8Bytes = 103

    public static func supportDirectoryURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectoryURL
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("GravityNotch", isDirectory: true)
    }

    public static func fallbackSocketURL(uid: uid_t = getuid()) -> URL {
        URL(fileURLWithPath: "/tmp/gn-agent-\(uid).sock")
    }

    /// Resolves `preferred` if its UTF-8 path fits inside Darwin's 103-byte `sun_path` limit,
    /// otherwise falls back safely to `/tmp/gn-agent-<uid>.sock`.
    public static func resolvedSocketURL(preferred: URL, uid: uid_t = getuid()) -> URL {
        if preferred.path.utf8.count <= maxSunPathUTF8Bytes {
            return preferred
        }
        return fallbackSocketURL(uid: uid)
    }

    public static func defaultSocketURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        uid: uid_t = getuid()
    ) -> URL {
        let preferred = supportDirectoryURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent("agent.sock")
        return resolvedSocketURL(preferred: preferred, uid: uid)
    }

    public static func defaultHookScriptURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        supportDirectoryURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent("gn-agent-hook.py")
    }

    public static func defaultClaudeSettingsURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectoryURL
            .appendingPathComponent(".claude", isDirectory: true)
            .appendingPathComponent("settings.json")
    }
}
