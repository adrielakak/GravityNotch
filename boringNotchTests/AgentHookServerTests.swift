//
//  AgentHookServerTests.swift
//  boringNotchTests
//
//  Real loopback AF_UNIX socket tests and Claude Code hook installer tests for Feature B2.
//

import Darwin
import Foundation
import XCTest

final class AgentHookServerTests: XCTestCase {
    private var tempDirectories: [URL] = []

    override func tearDown() {
        let fm = FileManager.default
        for dir in tempDirectories {
            try? fm.removeItem(at: dir)
        }
        tempDirectories.removeAll()
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeShortTempDirectory() throws -> URL {
        // Keep socket paths strictly under Darwin's 103-byte sun_path limit.
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gn-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        tempDirectories.append(dir)
        return dir
    }

    private func sendRawLineOverUnixSocket(
        socketPath: String,
        payload: Data,
        shutdownWriteAfterSend: Bool = false,
        receiveTimeoutSeconds: TimeInterval = 3.0
    ) throws -> Data {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(fd, 0, "Client socket() failed with errno \(errno)")
        defer { Darwin.close(fd) }

        var tv = timeval(
            tv_sec: Int(receiveTimeoutSeconds),
            tv_usec: Int32((receiveTimeoutSeconds.truncatingRemainder(dividingBy: 1)) * 1_000_000)
        )
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(socketPath.utf8CString)
        guard let offset = MemoryLayout<sockaddr_un>.offset(of: \.sun_path),
              bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else {
            throw NSError(domain: "AgentHookServerTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Socket path too long"])
        }
        addr.sun_len = UInt8(offset + bytes.count)
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            for (idx, b) in bytes.enumerated() {
                buf[idx] = UInt8(bitPattern: b)
            }
        }

        let connectResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connectResult == 0 else {
            throw NSError(domain: "AgentHookServerTests", code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "connect() failed: \(errno)"])
        }

        try payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var sent = 0
            while sent < raw.count {
                let n = Darwin.write(fd, base.advanced(by: sent), raw.count - sent)
                if n <= 0 {
                    throw NSError(domain: "AgentHookServerTests", code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "write() failed: \(errno)"])
                }
                sent += n
            }
        }

        if shutdownWriteAfterSend {
            _ = Darwin.shutdown(fd, SHUT_WR)
        }

        var response = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &chunk, chunk.count)
            if n > 0 {
                response.append(contentsOf: chunk.prefix(n))
                if chunk.prefix(n).contains(0x0A) {
                    break
                }
            } else {
                break
            }
        }
        return response
    }

    private func sendRequestOverUnixSocket(
        socketPath: String,
        request: AgentHookRequest,
        receiveTimeoutSeconds: TimeInterval = 3.0
    ) throws -> AgentHookResponse {
        var encoded = try JSONEncoder().encode(request)
        encoded.append(0x0A)
        let rawResponse = try sendRawLineOverUnixSocket(
            socketPath: socketPath,
            payload: encoded,
            receiveTimeoutSeconds: receiveTimeoutSeconds
        )
        let lineData = rawResponse.split(separator: 0x0A, maxSplits: 1).first.map(Data.init) ?? rawResponse
        return try JSONDecoder().decode(AgentHookResponse.self, from: lineData)
    }

    // MARK: - Socket Server Round-Trip Tests

    func testAllowDecisionOverLoopbackUnixSocketAndPermissions() throws {
        let dir = try makeShortTempDirectory()
        let sockURL = dir.appendingPathComponent("a.sock")
        let callbackQueue = DispatchQueue(label: "test.agent-hooks.allow")
        let receivedExp = expectation(description: "Server received PermissionRequest")

        let serverBox = LockedBox<AgentHookSocketServer>()
        let server = AgentHookSocketServer(
            socketURL: sockURL,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { false },
            onRequest: { request, timeout in
                XCTAssertEqual(request.id, "req-allow-1")
                XCTAssertEqual(request.agent, "Claude Code")
                XCTAssertEqual(request.event, .permissionRequest)
                XCTAssertEqual(request.toolName, "Bash")
                XCTAssertEqual(request.summary, "swift test")
                XCTAssertEqual(timeout, 30, accuracy: 0.01)
                serverBox.get()?.respondAsync(to: request.id, decision: .allow, reason: "Approved in test")
                receivedExp.fulfill()
            }
        )
        serverBox.set(server)
        try server.start()
        defer { server.stop() }

        // Verify strict 0700 directory and 0600 socket permissions.
        var dirStat = stat()
        XCTAssertEqual(Darwin.lstat(dir.path, &dirStat), 0)
        XCTAssertEqual(dirStat.st_mode & 0o777, 0o700)

        var sockStat = stat()
        XCTAssertEqual(Darwin.lstat(sockURL.path, &sockStat), 0)
        XCTAssertEqual(sockStat.st_mode & S_IFMT, S_IFSOCK)
        XCTAssertEqual(sockStat.st_mode & 0o777, 0o600)

        let request = AgentHookRequest(
            id: "req-allow-1",
            agent: "Claude Code",
            event: .permissionRequest,
            toolName: "Bash",
            summary: "\u{001B}[31mswift test\u{001B}[0m\n",
            cwd: "/tmp/repo",
            timeoutSeconds: 30
        )

        let response = try sendRequestOverUnixSocket(socketPath: server.socketURL.path, request: request)
        wait(for: [receivedExp], timeout: 2.0)

        XCTAssertEqual(response.id, "req-allow-1")
        XCTAssertEqual(response.decision, .allow)
        XCTAssertEqual(response.reason, "Approved in test")
    }

    func testDenyDecisionOverLoopbackUnixSocket() throws {
        let dir = try makeShortTempDirectory()
        let sockURL = dir.appendingPathComponent("d.sock")
        let callbackQueue = DispatchQueue(label: "test.agent-hooks.deny")

        let serverBox = LockedBox<AgentHookSocketServer>()
        let server = AgentHookSocketServer(
            socketURL: sockURL,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { false },
            onRequest: { request, _ in
                serverBox.get()?.respondAsync(to: request.id, decision: .deny, reason: "Denied dangerous rm")
            }
        )
        serverBox.set(server)
        try server.start()
        defer { server.stop() }

        let request = AgentHookRequest(
            id: "req-deny-1",
            agent: "Codex CLI",
            event: .preToolUse,
            toolName: "Bash",
            summary: "rm -rf /",
            timeoutSeconds: 20
        )
        let response = try sendRequestOverUnixSocket(socketPath: server.socketURL.path, request: request)
        XCTAssertEqual(response.id, "req-deny-1")
        XCTAssertEqual(response.decision, .deny)
        XCTAssertEqual(response.reason, "Denied dangerous rm")
    }

    func testHalfClosedShutdownWritePayloadReceivesAllowCleanly() throws {
        let dir = try makeShortTempDirectory()
        let sockURL = dir.appendingPathComponent("hc.sock")
        let callbackQueue = DispatchQueue(label: "test.agent-hooks.halfclose")

        let serverBox = LockedBox<AgentHookSocketServer>()
        let server = AgentHookSocketServer(
            socketURL: sockURL,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { false },
            onRequest: { request, _ in
                // Delay response briefly while peer socket is half-closed (SHUT_WR) to verify
                // readSource suspension avoids EV_EOF spin loops and preserves the pending connection.
                callbackQueue.asyncAfter(deadline: .now() + .milliseconds(120)) {
                    serverBox.get()?.respondAsync(to: request.id, decision: .allow, reason: "Half-close approved")
                }
            }
        )
        serverBox.set(server)
        try server.start()
        defer { server.stop() }

        // 1. Non-newline JSON object followed immediately by shutdown(fd, SHUT_WR).
        let rawPayload = try JSONEncoder().encode(
            AgentHookRequest(
                id: "req-halfclose-1",
                agent: "Codex CLI",
                event: .permissionRequest,
                toolName: "Bash",
                summary: "cargo test"
            )
        )
        let rawResp1 = try sendRawLineOverUnixSocket(
            socketPath: server.socketURL.path,
            payload: rawPayload,
            shutdownWriteAfterSend: true
        )
        let line1 = rawResp1.split(separator: 0x0A, maxSplits: 1).first.map(Data.init) ?? rawResp1
        let resp1 = try JSONDecoder().decode(AgentHookResponse.self, from: line1)
        XCTAssertEqual(resp1.id, "req-halfclose-1")
        XCTAssertEqual(resp1.decision, .allow)
        XCTAssertEqual(resp1.reason, "Half-close approved")

        // 2. Non-newline JSON with leading/trailing spaces + SHUT_WR (exercises EOF-buffered decode path).
        let paddedPayload = Data("   ".utf8) + (try JSONEncoder().encode(
            AgentHookRequest(
                id: "req-halfclose-2",
                agent: "OpenCode",
                event: .permissionRequest,
                toolName: "Edit",
                summary: "main.swift"
            )
        )) + Data("   ".utf8)
        let rawResp2 = try sendRawLineOverUnixSocket(
            socketPath: server.socketURL.path,
            payload: paddedPayload,
            shutdownWriteAfterSend: true
        )
        let line2 = rawResp2.split(separator: 0x0A, maxSplits: 1).first.map(Data.init) ?? rawResp2
        let resp2 = try JSONDecoder().decode(AgentHookResponse.self, from: line2)
        XCTAssertEqual(resp2.id, "req-halfclose-2")
        XCTAssertEqual(resp2.decision, .allow)

        // 3. Incomplete JSON + SHUT_WR (exercises EOF-buffered decode -> suspend -> resume-before-cancel).
        let rawResp3 = try sendRawLineOverUnixSocket(
            socketPath: server.socketURL.path,
            payload: Data("{\"id\":\"truncated\"".utf8),
            shutdownWriteAfterSend: true
        )
        let line3 = rawResp3.split(separator: 0x0A, maxSplits: 1).first.map(Data.init) ?? rawResp3
        let resp3 = try JSONDecoder().decode(AgentHookResponse.self, from: line3)
        XCTAssertEqual(resp3.decision, .passthrough)
        XCTAssertEqual(resp3.reason, "malformed_request")
        XCTAssertEqual(server.pendingCount, 0)
    }

    func testLockScreenImmediatelyRepliesPassthroughWithoutEnqueuing() throws {
        let dir = try makeShortTempDirectory()
        let sockURL = dir.appendingPathComponent("lock.sock")
        let callbackQueue = DispatchQueue(label: "test.agent-hooks.lock")
        let handlerCalled = LockedFlag()

        let server = AgentHookSocketServer(
            socketURL: sockURL,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { true },
            onRequest: { _, _ in
                handlerCalled.setTrue()
            }
        )
        try server.start()
        defer { server.stop() }

        let request = AgentHookRequest(
            id: "req-locked-1",
            agent: "Claude Code",
            event: .permissionRequest,
            toolName: "Edit",
            summary: "Secrets.swift",
            timeoutSeconds: 45
        )
        let response = try sendRequestOverUnixSocket(socketPath: server.socketURL.path, request: request)
        callbackQueue.sync {}

        XCTAssertEqual(response.id, "req-locked-1")
        XCTAssertEqual(response.decision, .passthrough)
        XCTAssertEqual(response.reason, "screen_locked")
        XCTAssertFalse(handlerCalled.value, "Locked screen must never enqueue or surface requests")
        XCTAssertEqual(server.pendingCount, 0)
    }

    func testShortTimeoutFailsOpenWithPassthrough() throws {
        let dir = try makeShortTempDirectory()
        let sockURL = dir.appendingPathComponent("to.sock")
        let callbackQueue = DispatchQueue(label: "test.agent-hooks.timeout")
        let expiredExp = expectation(description: "Request expired via fail-open deadline")

        let server = AgentHookSocketServer(
            socketURL: sockURL,
            defaultTimeoutSeconds: 0.25,
            minimumTimeoutSeconds: 0.15,
            maximumTimeoutSeconds: 120,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { false },
            onRequest: { _, _ in
                // Intentionally ignore to exercise fail-open deadline timer.
            },
            onRequestClosed: { id, reason in
                XCTAssertEqual(id, "req-timeout-1")
                XCTAssertEqual(reason, .timeout)
                expiredExp.fulfill()
            }
        )
        try server.start()
        defer { server.stop() }

        let request = AgentHookRequest(
            id: "req-timeout-1",
            agent: "OpenCode",
            event: .permissionRequest,
            toolName: "Bash",
            summary: "npm run build",
            timeoutSeconds: 0.25
        )

        let started = Date()
        let response = try sendRequestOverUnixSocket(
            socketPath: server.socketURL.path,
            request: request,
            receiveTimeoutSeconds: 3.0
        )
        let elapsed = Date().timeIntervalSince(started)

        wait(for: [expiredExp], timeout: 2.0)
        XCTAssertEqual(response.id, "req-timeout-1")
        XCTAssertEqual(response.decision, .passthrough)
        XCTAssertEqual(response.reason, "timeout")
        XCTAssertLessThan(elapsed, 2.0)
        XCTAssertEqual(server.pendingCount, 0)
    }

    func testStopFailsOpenPendingRequestAndUnlinksSocket() throws {
        let dir = try makeShortTempDirectory()
        let sockURL = dir.appendingPathComponent("stop.sock")
        let callbackQueue = DispatchQueue(label: "test.agent-hooks.stop")
        let arrivedExp = expectation(description: "Request reached server before stop")

        let server = AgentHookSocketServer(
            socketURL: sockURL,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { false },
            onRequest: { _, _ in
                arrivedExp.fulfill()
            }
        )
        try server.start()

        let request = AgentHookRequest(
            id: "req-stop-1",
            agent: "Claude Code",
            event: .permissionRequest,
            toolName: "Write",
            summary: "README.md",
            timeoutSeconds: 60
        )

        let responseExp = expectation(description: "Client received fail-open passthrough on stop()")
        let responseBox = LockedBox<AgentHookResponse>()

        DispatchQueue.global(qos: .userInitiated).async {
            if let resp = try? self.sendRequestOverUnixSocket(
                socketPath: server.socketURL.path,
                request: request,
                receiveTimeoutSeconds: 3.0
            ) {
                responseBox.set(resp)
            }
            responseExp.fulfill()
        }

        wait(for: [arrivedExp], timeout: 2.0)
        server.stop()
        wait(for: [responseExp], timeout: 2.0)

        XCTAssertEqual(responseBox.get()?.id, "req-stop-1")
        XCTAssertEqual(responseBox.get()?.decision, .passthrough)
        XCTAssertEqual(responseBox.get()?.reason, "server_stopped")
        XCTAssertFalse(FileManager.default.fileExists(atPath: server.socketURL.path))
    }

    func testMalformedJSONResilienceAndSubsequentValidRequest() throws {
        let dir = try makeShortTempDirectory()
        let sockURL = dir.appendingPathComponent("mal.sock")
        let callbackQueue = DispatchQueue(label: "test.agent-hooks.malformed")

        let serverBox = LockedBox<AgentHookSocketServer>()
        let server = AgentHookSocketServer(
            socketURL: sockURL,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { false },
            onRequest: { request, _ in
                serverBox.get()?.respondAsync(to: request.id, decision: .allow)
            }
        )
        serverBox.set(server)
        try server.start()
        defer { server.stop() }

        // 1. Corrupt JSON -> clean fail-open passthrough.
        let malformedRaw = try sendRawLineOverUnixSocket(
            socketPath: server.socketURL.path,
            payload: Data("{broken-json\n".utf8)
        )
        let malformedLine = malformedRaw.split(separator: 0x0A, maxSplits: 1).first.map(Data.init) ?? malformedRaw
        let malformedResp = try JSONDecoder().decode(AgentHookResponse.self, from: malformedLine)
        XCTAssertEqual(malformedResp.decision, .passthrough)
        XCTAssertEqual(malformedResp.reason, "malformed_request")

        // 2. Oversized payload (> 64 KB) -> clean fail-open passthrough without crashing.
        let oversized = Data(repeating: UInt8(ascii: "A"), count: 70_000) + Data([0x0A])
        let oversizedRaw = try sendRawLineOverUnixSocket(
            socketPath: server.socketURL.path,
            payload: oversized
        )
        let oversizedLine = oversizedRaw.split(separator: 0x0A, maxSplits: 1).first.map(Data.init) ?? oversizedRaw
        let oversizedResp = try JSONDecoder().decode(AgentHookResponse.self, from: oversizedLine)
        XCTAssertEqual(oversizedResp.decision, .passthrough)

        // 3. Subsequent valid request still succeeds cleanly.
        let validRequest = AgentHookRequest(
            id: "req-after-malformed",
            agent: "Gemini CLI",
            event: .permissionRequest,
            toolName: "Bash",
            summary: "echo ok"
        )
        let validResp = try sendRequestOverUnixSocket(socketPath: server.socketURL.path, request: validRequest)
        XCTAssertEqual(validResp.id, "req-after-malformed")
        XCTAssertEqual(validResp.decision, .allow)
    }

    // MARK: - Protocol Sanitization, Timeout Clamping & Fallback Path Tests

    func testSanitizerTimeoutClampingAndLongSunPathFallback() {
        let dirty = "\u{001B}[32mhello\u{001B}[0m\u{202E}\u{0007}\n  world\t\t"
        XCTAssertEqual(AgentHookSanitizer.sanitizeText(dirty, maxLength: 64), "hello world")

        let longText = String(repeating: "x", count: 300)
        let truncated = AgentHookSanitizer.sanitizeText(longText, maxLength: 16)
        XCTAssertEqual(truncated.count, 16)
        XCTAssertTrue(truncated.hasSuffix("…"))

        XCTAssertNil(AgentHookSanitizer.sanitizePath("/tmp/bad\u{0000}path"))
        XCTAssertEqual(AgentHookSanitizer.sanitizePath("  /tmp/repo\n"), "/tmp/repo")

        XCTAssertEqual(AgentHookSanitizer.clampedTimeoutSeconds(1), 5)
        XCTAssertEqual(AgentHookSanitizer.clampedTimeoutSeconds(45), 45)
        XCTAssertEqual(AgentHookSanitizer.clampedTimeoutSeconds(999), 120)
        XCTAssertEqual(AgentHookSanitizer.clampedTimeoutSeconds(nil), 45)
        XCTAssertEqual(AgentHookSanitizer.clampedTimeoutSeconds(.nan), 45)

        let overlyLong = URL(fileURLWithPath: "/" + String(repeating: "a", count: 120) + "/agent.sock")
        let resolved = AgentHookSocketPath.resolvedSocketURL(preferred: overlyLong, uid: 501)
        XCTAssertEqual(resolved.path, "/tmp/gn-agent-501.sock")
        XCTAssertLessThanOrEqual(resolved.path.utf8.count, AgentHookSocketPath.maxSunPathUTF8Bytes)
    }

    // MARK: - Claude Code Hook Installer Round-Trip & Live Script Tests

    func testClaudeCodeInstallerAtomicRoundTripPreservesUnrelatedSettingsAndRunsScript() throws {
        let dir = try makeShortTempDirectory()
        let settingsURL = dir.appendingPathComponent("settings.json")
        let scriptURL = dir.appendingPathComponent("gn-agent-hook.py")
        let sockURL = dir.appendingPathComponent("hook.sock")

        // Seed an existing settings.json with unrelated keys + existing user hooks.
        let initialSettings: [String: Any] = [
            "theme": "dark",
            "permissions": [
                "allow": ["Read", "Glob"]
            ],
            "hooks": [
                "PermissionRequest": [
                    [
                        "matcher": "Read",
                        "hooks": [
                            [
                                "type": "command",
                                "command": "/usr/local/bin/my-existing-hook.sh"
                            ]
                        ]
                    ]
                ],
                "PostToolUse": [
                    [
                        "matcher": "",
                        "hooks": [
                            [
                                "type": "command",
                                "command": "echo post-tool"
                            ]
                        ]
                    ]
                ]
            ]
        ]
        let initialData = try JSONSerialization.data(withJSONObject: initialSettings, options: [.prettyPrinted, .sortedKeys])
        try initialData.write(to: settingsURL)

        let installer = AgentHookInstaller(
            settingsURL: settingsURL,
            scriptURL: scriptURL,
            socketURL: sockURL
        )
        XCTAssertEqual(installer.status(), .notInstalled)

        // 1. Install and verify backup, permissions, idempotency, and preservation of user settings.
        let installResult = try installer.install()
        XCTAssertEqual(installer.status(), .installed)
        XCTAssertNotNil(installResult.backupURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: installer.backupURL.path))
        XCTAssertEqual(try Data(contentsOf: installer.backupURL), initialData)

        var scriptStat = stat()
        XCTAssertEqual(Darwin.lstat(scriptURL.path, &scriptStat), 0)
        XCTAssertEqual(scriptStat.st_mode & 0o777, 0o755)

        // Re-running install must not duplicate hook entries or overwrite original .bak.
        let secondInstall = try installer.install()
        XCTAssertNil(secondInstall.backupURL)
        XCTAssertEqual(installer.status(), .installed)

        let mergedDict = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(contentsOf: settingsURL)) as? [String: Any]
        )
        XCTAssertEqual(mergedDict["theme"] as? String, "dark")
        let mergedHooks = try XCTUnwrap(mergedDict["hooks"] as? [String: Any])
        let permGroups = try XCTUnwrap(mergedHooks["PermissionRequest"] as? [[String: Any]])
        XCTAssertEqual(permGroups.count, 2, "Must preserve existing user hook and add exactly one GravityNotch hook")
        XCTAssertNotNil(mergedHooks["PostToolUse"])
        XCTAssertNotNil(mergedHooks["Notification"])
        XCTAssertNotNil(mergedHooks["Stop"])

        // 2. Execute installed script when socket does NOT exist -> exits 0 with empty stdout (fail-open).
        let failOpenOutput = try runHookScript(
            scriptURL: scriptURL,
            socketOverride: dir.appendingPathComponent("missing.sock").path,
            stdinJSON: #"{"hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"ls"}}"#
        )
        XCTAssertEqual(failOpenOutput.exitCode, 0)
        XCTAssertTrue(failOpenOutput.stdout.isEmpty)

        // 3. Execute installed script against a LIVE AgentHookSocketServer configured with 90s user timeout
        //    -> verifies script omits hardcoded timeoutSeconds so server honors user's 90s setting, and translates Allow!
        let callbackQueue = DispatchQueue(label: "test.agent-hooks.script-live")
        let serverBox = LockedBox<AgentHookSocketServer>()
        let server = AgentHookSocketServer(
            socketURL: sockURL,
            defaultTimeoutSeconds: 90,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { false },
            onRequest: { request, effectiveTimeout in
                XCTAssertEqual(request.agent, "Claude Code")
                XCTAssertEqual(request.event, .permissionRequest)
                XCTAssertEqual(request.toolName, "Bash")
                XCTAssertEqual(request.summary, "git status")
                XCTAssertNil(request.timeoutSeconds, "Actionable hook script must not override user's timeout setting")
                XCTAssertEqual(effectiveTimeout, 90, accuracy: 0.01)
                serverBox.get()?.respondAsync(to: request.id, decision: .allow, reason: "Approved")
            }
        )
        serverBox.set(server)
        try server.start()
        defer { server.stop() }

        let liveOutput = try runHookScript(
            scriptURL: scriptURL,
            socketOverride: server.socketURL.path,
            stdinJSON: #"{"hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"git status"},"cwd":"/tmp"}"#
        )
        XCTAssertEqual(liveOutput.exitCode, 0)
        let hookJSON = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(liveOutput.stdout.utf8)) as? [String: Any]
        )
        let specific = try XCTUnwrap(hookJSON["hookSpecificOutput"] as? [String: Any])
        XCTAssertEqual(specific["hookEventName"] as? String, "PermissionRequest")
        let decision = try XCTUnwrap(specific["decision"] as? [String: Any])
        XCTAssertEqual(decision["behavior"] as? String, "allow")

        // 4. Verify PreToolUse deny output via the real hook script as well.
        server.stop()
        let denyBox = LockedBox<AgentHookSocketServer>()
        let denyServer = AgentHookSocketServer(
            socketURL: sockURL,
            callbackQueue: callbackQueue,
            isScreenLockedProvider: { false },
            onRequest: { request, _ in
                XCTAssertEqual(request.event, .preToolUse)
                denyBox.get()?.respondAsync(to: request.id, decision: .deny, reason: "Blocked by user")
            }
        )
        denyBox.set(denyServer)
        try denyServer.start()
        defer { denyServer.stop() }

        let denyOutput = try runHookScript(
            scriptURL: scriptURL,
            socketOverride: denyServer.socketURL.path,
            eventArg: "PreToolUse",
            stdinJSON: #"{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"rm -rf build"}}"#
        )
        XCTAssertEqual(denyOutput.exitCode, 0)
        let denyJSON = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(denyOutput.stdout.utf8)) as? [String: Any]
        )
        let denySpecific = try XCTUnwrap(denyJSON["hookSpecificOutput"] as? [String: Any])
        XCTAssertEqual(denySpecific["hookEventName"] as? String, "PreToolUse")
        XCTAssertEqual(denySpecific["permissionDecision"] as? String, "deny")
        XCTAssertEqual(denySpecific["permissionDecisionReason"] as? String, "Blocked by user")

        // 5. Uninstall -> removes ONLY GravityNotch entries + script, preserving all user keys and hooks.
        try installer.uninstall()
        XCTAssertEqual(installer.status(), .notInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scriptURL.path))

        let afterUninstall = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(contentsOf: settingsURL)) as? [String: Any]
        )
        XCTAssertEqual(afterUninstall["theme"] as? String, "dark")
        let remainingPermissions = try XCTUnwrap(afterUninstall["permissions"] as? [String: Any])
        XCTAssertEqual(remainingPermissions["allow"] as? [String], ["Read", "Glob"])
        let remainingHooks = try XCTUnwrap(afterUninstall["hooks"] as? [String: Any])
        let remainingPermGroups = try XCTUnwrap(remainingHooks["PermissionRequest"] as? [[String: Any]])
        XCTAssertEqual(remainingPermGroups.count, 1)
        let remainingInner = try XCTUnwrap(remainingPermGroups.first?["hooks"] as? [[String: Any]])
        XCTAssertEqual(remainingInner.first?["command"] as? String, "/usr/local/bin/my-existing-hook.sh")
        XCTAssertNotNil(remainingHooks["PostToolUse"])
        XCTAssertNil(remainingHooks["Notification"])
        XCTAssertNil(remainingHooks["Stop"])
    }

    func testServerRefusesSymlinkAndInstallerRefusesCorruptJSON() throws {
        let dir = try makeShortTempDirectory()
        let targetFile = dir.appendingPathComponent("real.txt")
        try Data("do-not-delete".utf8).write(to: targetFile)
        let symlinkSock = dir.appendingPathComponent("sym.sock")
        try FileManager.default.createSymbolicLink(at: symlinkSock, withDestinationURL: targetFile)

        let server = AgentHookSocketServer(
            socketURL: symlinkSock,
            isScreenLockedProvider: { false },
            onRequest: { _, _ in }
        )
        XCTAssertThrowsError(try server.start()) { error in
            XCTAssertEqual(error as? AgentHookServerError, .unsafeExistingPath(symlinkSock.path))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: targetFile.path))

        let corruptSettings = dir.appendingPathComponent("corrupt.json")
        try Data("{not json".utf8).write(to: corruptSettings)
        let installer = AgentHookInstaller(
            settingsURL: corruptSettings,
            scriptURL: dir.appendingPathComponent("gn-agent-hook.py"),
            socketURL: dir.appendingPathComponent("ok.sock")
        )
        XCTAssertThrowsError(try installer.install()) { error in
            XCTAssertEqual(error as? AgentHookInstallerError, .invalidSettingsJSON(corruptSettings.path))
        }
        XCTAssertEqual(try String(contentsOf: corruptSettings), "{not json")
    }

    private func runHookScript(
        scriptURL: URL,
        socketOverride: String,
        eventArg: String = "PermissionRequest",
        stdinJSON: String
    ) throws -> (exitCode: Int32, stdout: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        proc.arguments = ["python3", scriptURL.path, "--event", eventArg]
        var env = ProcessInfo.processInfo.environment
        env["GRAVITYNOTCH_AGENT_SOCK"] = socketOverride
        proc.environment = env

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        proc.standardInput = stdinPipe
        proc.standardOutput = stdoutPipe
        proc.standardError = FileHandle.nullDevice

        try proc.run()
        if let data = stdinJSON.data(using: .utf8) {
            stdinPipe.fileHandleForWriting.write(data)
        }
        try? stdinPipe.fileHandleForWriting.close()

        let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return (proc.terminationStatus, String(data: outData, encoding: .utf8) ?? "")
    }
}

// MARK: - Sendable Test Helpers

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false

    func setTrue() {
        lock.lock()
        flag = true
        lock.unlock()
    }

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return flag
    }
}

private final class LockedBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T?

    func set(_ value: T) {
        lock.lock()
        storage = value
        lock.unlock()
    }

    func get() -> T? {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
