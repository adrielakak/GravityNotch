//
//  AgentHookSocketServer.swift
//  boringNotch
//
//  Event-driven local Unix domain socket server (AF_UNIX, SOCK_STREAM) using
//  DispatchSource on a dedicated serial queue (0% idle CPU, zero polling timers).
//  Enforces strict fail-open semantics on screen lock, timeout, malformed input,
//  and server shutdown so local CLI coding agents never hang.
//

import Darwin
import Dispatch
import Foundation

// MARK: - Server Errors & Close Reasons

public enum AgentHookServerError: Error, LocalizedError, Equatable, Sendable {
    case socketPathTooLong(String)
    case unsafeExistingPath(String)
    case directoryCreationFailed(String)
    case socketCreationFailed(Int32)
    case bindFailed(Int32)
    case listenFailed(Int32)

    public var errorDescription: String? {
        switch self {
        case .socketPathTooLong(let path):
            return "Unix socket path exceeds 103-byte limit: \(path)"
        case .unsafeExistingPath(let path):
            return "Refusing to replace non-socket path at \(path)"
        case .directoryCreationFailed(let path):
            return "Could not prepare socket directory at \(path)"
        case .socketCreationFailed(let code):
            return "socket() failed with errno \(code)"
        case .bindFailed(let code):
            return "bind() failed with errno \(code)"
        case .listenFailed(let code):
            return "listen() failed with errno \(code)"
        }
    }
}

public enum AgentHookCloseReason: String, Sendable, Equatable {
    case answered
    case timeout
    case screenLocked = "screen_locked"
    case serverStopped = "server_stopped"
    case clientDisconnected = "client_disconnected"
    case malformedRequest = "malformed_request"
}

// MARK: - Unix Domain Socket Server

/// Local-only AF_UNIX stream socket server for GravityNotch AI agent hooks.
///
/// Threading contract: all mutable state is isolated on `serverQueue`.
/// Handlers (`onRequest`, `onRequestClosed`) are dispatched asynchronously onto
/// `callbackQueue` so consumer work never blocks the socket event loop.
public final class AgentHookSocketServer: @unchecked Sendable {
    public typealias ScreenLockProvider = @Sendable () -> Bool
    public typealias RequestHandler = @Sendable (AgentHookRequest, TimeInterval) -> Void
    public typealias RequestClosedHandler = @Sendable (String, AgentHookCloseReason) -> Void

    private static let maxRequestBytes = 64 * 1024
    private static let maxConcurrentConnections = 32
    private static let initialReadTimeoutSeconds: TimeInterval = 2.0
    private static let queueTokenKey = DispatchSpecificKey<UUID>()

    public let socketURL: URL

    private let serverQueue = DispatchQueue(
        label: "theboringteam.boringnotch.agent-hooks.socket-server",
        qos: .userInitiated
    )
    private let queueToken = UUID()
    private let callbackQueue: DispatchQueue
    private let isScreenLockedProvider: ScreenLockProvider
    private let defaultTimeoutSeconds: TimeInterval
    private let minimumTimeoutSeconds: TimeInterval
    private let maximumTimeoutSeconds: TimeInterval
    private let onRequest: RequestHandler
    private let onRequestClosed: RequestClosedHandler?

    private var acceptSource: DispatchSourceRead?
    private var listenFD: Int32 = -1
    private var running = false
    private var boundSocketPath: String?

    private var connections: [ObjectIdentifier: ClientConnection] = [:]
    private var pendingByRequestID: [String: ClientConnection] = [:]

    public init(
        socketURL: URL = AgentHookSocketPath.defaultSocketURL(),
        defaultTimeoutSeconds: TimeInterval = AgentHookSanitizer.defaultTimeoutSeconds,
        minimumTimeoutSeconds: TimeInterval = AgentHookSanitizer.minimumTimeoutSeconds,
        maximumTimeoutSeconds: TimeInterval = AgentHookSanitizer.maximumTimeoutSeconds,
        callbackQueue: DispatchQueue = .main,
        isScreenLockedProvider: @escaping ScreenLockProvider,
        onRequest: @escaping RequestHandler,
        onRequestClosed: RequestClosedHandler? = nil
    ) {
        self.socketURL = AgentHookSocketPath.resolvedSocketURL(preferred: socketURL)
        self.defaultTimeoutSeconds = defaultTimeoutSeconds
        self.minimumTimeoutSeconds = minimumTimeoutSeconds
        self.maximumTimeoutSeconds = maximumTimeoutSeconds
        self.callbackQueue = callbackQueue
        self.isScreenLockedProvider = isScreenLockedProvider
        self.onRequest = onRequest
        self.onRequestClosed = onRequestClosed
        self.serverQueue.setSpecific(key: Self.queueTokenKey, value: self.queueToken)
    }

    deinit {
        stop()
    }

    private func performOnServerQueue<T>(_ body: () throws -> T) rethrows -> T {
        if DispatchQueue.getSpecific(key: Self.queueTokenKey) == queueToken {
            return try body()
        }
        return try serverQueue.sync(execute: body)
    }

    public var isRunning: Bool {
        performOnServerQueue { running }
    }

    public var pendingCount: Int {
        performOnServerQueue { pendingByRequestID.count }
    }

    /// Starts listening on `socketURL` (0700 parent dir, 0600 socket, event-driven `DispatchSource`).
    public func start() throws {
        try performOnServerQueue {
            if running { return }

            let path = socketURL.path
            guard path.utf8.count <= AgentHookSocketPath.maxSunPathUTF8Bytes else {
                throw AgentHookServerError.socketPathTooLong(path)
            }

            try prepareParentDirectory(for: socketURL)
            try removeStaleSocketIfSafe(at: path)

            let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else {
                throw AgentHookServerError.socketCreationFailed(errno)
            }

            configureDescriptor(fd)

            var addr = sockaddr_un()
            addr.sun_family = sa_family_t(AF_UNIX)
            let pathBytes = Array(path.utf8CString)
            let maxSize = MemoryLayout.size(ofValue: addr.sun_path)
            guard pathBytes.count <= maxSize,
                  let sunPathOffset = MemoryLayout<sockaddr_un>.offset(of: \.sun_path) else {
                Darwin.close(fd)
                throw AgentHookServerError.socketPathTooLong(path)
            }
            addr.sun_len = UInt8(sunPathOffset + pathBytes.count)
            withUnsafeMutableBytes(of: &addr.sun_path) { rawBuffer in
                for (index, byte) in pathBytes.enumerated() {
                    rawBuffer[index] = UInt8(bitPattern: byte)
                }
            }

            let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
            let bindResult = withUnsafePointer(to: &addr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    Darwin.bind(fd, sockPtr, addrLen)
                }
            }
            guard bindResult == 0 else {
                let code = errno
                Darwin.close(fd)
                throw AgentHookServerError.bindFailed(code)
            }

            // Owner read/write only (0600).
            _ = Darwin.chmod(path, 0o600)

            guard Darwin.listen(fd, 16) == 0 else {
                let code = errno
                Darwin.close(fd)
                Darwin.unlink(path)
                throw AgentHookServerError.listenFailed(code)
            }

            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: serverQueue)
            source.setEventHandler { [weak self] in
                self?.acceptPendingConnections()
            }
            // Capture the raw FD by value so deallocation/cancellation always closes it cleanly with zero retain cycle.
            let fdToClose = fd
            source.setCancelHandler {
                Darwin.close(fdToClose)
            }

            listenFD = fd
            acceptSource = source
            boundSocketPath = path
            running = true
            source.resume()
        }
    }

    /// Stops accepting new connections, replies `passthrough` to every pending request,
    /// cancels all DispatchSources, closes all FDs, and unlinks the socket path.
    public func stop(reason: AgentHookCloseReason = .serverStopped) {
        performOnServerQueue {
            if !running && acceptSource == nil && connections.isEmpty {
                return
            }
            running = false

            let active = Array(connections.values)
            connections.removeAll()
            pendingByRequestID.removeAll()

            for connection in active {
                connection.failOpenAndClose(
                    reason: reason,
                    notifyCallback: true
                )
            }

            if let source = acceptSource {
                acceptSource = nil
                listenFD = -1
                source.cancel()
            } else if listenFD >= 0 {
                Darwin.close(listenFD)
                listenFD = -1
            }

            if let path = boundSocketPath {
                boundSocketPath = nil
                removeSocketUnchecked(at: path)
            }
        }
    }

    /// Replies immediately to a pending request by ID. Returns `true` if a matching live request was answered.
    @discardableResult
    public func respond(
        to requestID: String,
        decision: AgentHookDecision,
        reason: String? = nil
    ) -> Bool {
        performOnServerQueue {
            guard let connection = pendingByRequestID.removeValue(forKey: requestID) else {
                return false
            }
            connections.removeValue(forKey: ObjectIdentifier(connection))
            connection.sendAndClose(
                response: AgentHookResponse(id: requestID, decision: decision, reason: reason),
                closeReason: .answered,
                notifyCallback: false
            )
            return true
        }
    }

    /// Non-blocking respond variant for UI button actions so `@MainActor` never waits on the socket queue.
    public func respondAsync(
        to requestID: String,
        decision: AgentHookDecision,
        reason: String? = nil
    ) {
        serverQueue.async { [weak self] in
            guard let self, let connection = self.pendingByRequestID.removeValue(forKey: requestID) else {
                return
            }
            self.connections.removeValue(forKey: ObjectIdentifier(connection))
            connection.sendAndClose(
                response: AgentHookResponse(id: requestID, decision: decision, reason: reason),
                closeReason: .answered,
                notifyCallback: false
            )
        }
    }

    /// Immediately fails open every currently pending request without stopping the listener.
    public func failOpenAllPending(reason: AgentHookCloseReason = .screenLocked) {
        serverQueue.async { [weak self] in
            guard let self else { return }
            let pending = Array(self.pendingByRequestID.values)
            self.pendingByRequestID.removeAll()
            for connection in pending {
                self.connections.removeValue(forKey: ObjectIdentifier(connection))
                connection.failOpenAndClose(reason: reason, notifyCallback: true)
            }
        }
    }

    // MARK: - Connection Acceptance & Lifecycle (serverQueue)

    private func acceptPendingConnections() {
        guard running, listenFD >= 0 else { return }

        while true {
            var clientAddr = sockaddr_un()
            var clientAddrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    Darwin.accept(listenFD, sockPtr, &clientAddrLen)
                }
            }

            if clientFD < 0 {
                let err = errno
                if err == EINTR { continue }
                // EAGAIN / EWOULDBLOCK drains the listen backlog cleanly.
                break
            }

            configureDescriptor(clientFD)

            // Only allow processes running under the exact same macOS UID.
            var peerUID: uid_t = 0
            var peerGID: gid_t = 0
            guard Darwin.getpeereid(clientFD, &peerUID, &peerGID) == 0, peerUID == getuid() else {
                Darwin.close(clientFD)
                continue
            }

            // Fail open immediately if saturated so clients never block.
            if connections.count >= Self.maxConcurrentConnections {
                Self.writeJSONLine(
                    AgentHookResponse(id: "", decision: .passthrough, reason: "server_busy"),
                    to: clientFD
                )
                Darwin.close(clientFD)
                continue
            }

            let connection = ClientConnection(
                fd: clientFD,
                queue: serverQueue,
                maxRequestBytes: Self.maxRequestBytes,
                readTimeoutSeconds: Self.initialReadTimeoutSeconds
            )
            let key = ObjectIdentifier(connection)
            connections[key] = connection

            connection.start(
                onDecodedRequest: { [weak self, weak connection] request in
                    guard let self, let connection else { return }
                    self.handleDecodedRequest(request, on: connection)
                },
                onClosed: { [weak self, weak connection] requestID, reason in
                    guard let self else { return }
                    if let connection {
                        self.connections.removeValue(forKey: ObjectIdentifier(connection))
                        if let requestID, self.pendingByRequestID[requestID] === connection {
                            self.pendingByRequestID.removeValue(forKey: requestID)
                        }
                    }
                    if let requestID, let closedHandler = self.onRequestClosed {
                        self.callbackQueue.async {
                            closedHandler(requestID, reason)
                        }
                    }
                }
            )
        }
    }

    private func handleDecodedRequest(_ rawRequest: AgentHookRequest, on connection: ClientConnection) {
        let request = rawRequest.sanitized()
        let key = ObjectIdentifier(connection)

        // Strict lock-screen privacy & fail-open guarantee:
        // Never enqueue or display a request while locked; immediately reply passthrough.
        if isScreenLockedProvider() {
            connections.removeValue(forKey: key)
            connection.sendAndClose(
                response: AgentHookResponse(
                    id: request.id,
                    decision: .passthrough,
                    reason: AgentHookCloseReason.screenLocked.rawValue
                ),
                closeReason: .screenLocked,
                notifyCallback: false
            )
            return
        }

        // Prevent duplicate active request IDs from overwriting an in-flight connection.
        if pendingByRequestID[request.id] != nil {
            connections.removeValue(forKey: key)
            connection.sendAndClose(
                response: AgentHookResponse(
                    id: request.id,
                    decision: .passthrough,
                    reason: "duplicate_request_id"
                ),
                closeReason: .malformedRequest,
                notifyCallback: false
            )
            return
        }

        let effectiveTimeout = AgentHookSanitizer.clampedTimeoutSeconds(
            request.timeoutSeconds,
            defaultTimeout: defaultTimeoutSeconds,
            minimum: minimumTimeoutSeconds,
            maximum: maximumTimeoutSeconds
        )

        pendingByRequestID[request.id] = connection
        connection.armDecisionDeadline(requestID: request.id, timeoutSeconds: effectiveTimeout)

        let handler = onRequest
        callbackQueue.async {
            handler(request, effectiveTimeout)
        }
    }

    // MARK: - Filesystem & Descriptor Helpers

    private func prepareParentDirectory(for url: URL) throws {
        let parentURL = url.deletingLastPathComponent()
        let standardizedParent = parentURL.standardizedFileURL.path
        let fm = FileManager.default

        if !fm.fileExists(atPath: standardizedParent) {
            do {
                try fm.createDirectory(
                    at: parentURL,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
            } catch {
                throw AgentHookServerError.directoryCreationFailed(standardizedParent)
            }
        }

        let sharedTempPaths: Set<String> = [
            "/tmp",
            "/private/tmp",
            fm.temporaryDirectory.standardizedFileURL.path
        ]
        if !sharedTempPaths.contains(standardizedParent) {
            _ = Darwin.chmod(standardizedParent, 0o700)
        }
    }

    private func removeStaleSocketIfSafe(at path: String) throws {
        var st = stat()
        if Darwin.lstat(path, &st) != 0 {
            if errno == ENOENT { return }
            throw AgentHookServerError.unsafeExistingPath(path)
        }

        // Refuse to unlink symlinks, regular files, or directories.
        guard (st.st_mode & S_IFMT) == S_IFSOCK else {
            throw AgentHookServerError.unsafeExistingPath(path)
        }
        _ = Darwin.unlink(path)
    }

    private func removeSocketUnchecked(at path: String) {
        var st = stat()
        if Darwin.lstat(path, &st) == 0, (st.st_mode & S_IFMT) == S_IFSOCK {
            _ = Darwin.unlink(path)
        }
    }

    private func configureDescriptor(_ fd: Int32) {
        let flags = Darwin.fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = Darwin.fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }
        let fdFlags = Darwin.fcntl(fd, F_GETFD, 0)
        if fdFlags >= 0 {
            _ = Darwin.fcntl(fd, F_SETFD, fdFlags | FD_CLOEXEC)
        }
        var noSigPipe: Int32 = 1
        _ = Darwin.setsockopt(
            fd,
            SOL_SOCKET,
            SO_NOSIGPIPE,
            &noSigPipe,
            socklen_t(MemoryLayout<Int32>.size)
        )
    }

    fileprivate static func writeJSONLine(_ response: AgentHookResponse, to fd: Int32) {
        guard fd >= 0 else { return }
        let encoder = JSONEncoder()
        guard var data = try? encoder.encode(response) else { return }
        data.append(0x0A) // '\n'

        data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return }
            var totalWritten = 0
            let count = rawBuffer.count
            var retries = 0

            while totalWritten < count && retries < 8 {
                let written = Darwin.write(fd, base.advanced(by: totalWritten), count - totalWritten)
                if written > 0 {
                    totalWritten += written
                } else if written < 0 {
                    let err = errno
                    if err == EINTR {
                        retries += 1
                        continue
                    }
                    break
                } else {
                    break
                }
            }
        }
    }
}

// MARK: - Per-Connection State Machine (serverQueue-only)

private final class ClientConnection {
    private var fd: Int32
    private let queue: DispatchQueue
    private let maxRequestBytes: Int
    private let readTimeoutSeconds: TimeInterval

    private var readSource: DispatchSourceRead?
    private var isReadSourceSuspended = false
    private var deadlineTimer: DispatchSourceTimer?
    private var buffer = Data()
    private var hasDecodedRequest = false
    private var clientHalfClosedWrite = false
    private var activeRequestID: String?
    private var isClosed = false

    private var onDecodedRequest: ((AgentHookRequest) -> Void)?
    private var onClosed: ((String?, AgentHookCloseReason) -> Void)?

    init(
        fd: Int32,
        queue: DispatchQueue,
        maxRequestBytes: Int,
        readTimeoutSeconds: TimeInterval
    ) {
        self.fd = fd
        self.queue = queue
        self.maxRequestBytes = maxRequestBytes
        self.readTimeoutSeconds = readTimeoutSeconds
    }

    deinit {
        if !isClosed {
            if let timer = deadlineTimer {
                deadlineTimer = nil
                timer.cancel()
            }
            cancelReadSourceCleanly()
        }
    }

    func start(
        onDecodedRequest: @escaping (AgentHookRequest) -> Void,
        onClosed: @escaping (String?, AgentHookCloseReason) -> Void
    ) {
        self.onDecodedRequest = onDecodedRequest
        self.onClosed = onClosed

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            self?.handleReadable()
        }
        let fdToClose = fd
        source.setCancelHandler {
            Darwin.close(fdToClose)
        }
        readSource = source
        source.resume()

        scheduleTimer(after: readTimeoutSeconds) { [weak self] in
            guard let self, !self.isClosed, !self.hasDecodedRequest else { return }
            self.sendAndClose(
                response: AgentHookResponse(id: "", decision: .passthrough, reason: "read_timeout"),
                closeReason: .malformedRequest,
                notifyCallback: false
            )
        }
    }

    func armDecisionDeadline(requestID: String, timeoutSeconds: TimeInterval) {
        guard !isClosed else { return }
        activeRequestID = requestID
        scheduleTimer(after: timeoutSeconds) { [weak self] in
            guard let self, !self.isClosed else { return }
            self.failOpenAndClose(reason: .timeout, notifyCallback: true)
        }
    }

    func failOpenAndClose(reason: AgentHookCloseReason, notifyCallback: Bool) {
        let reqID = activeRequestID ?? ""
        sendAndClose(
            response: AgentHookResponse(id: reqID, decision: .passthrough, reason: reason.rawValue),
            closeReason: reason,
            notifyCallback: notifyCallback
        )
    }

    func sendAndClose(
        response: AgentHookResponse,
        closeReason: AgentHookCloseReason,
        notifyCallback: Bool
    ) {
        guard !isClosed else { return }
        if fd >= 0 {
            AgentHookSocketServer.writeJSONLine(response, to: fd)
        }
        closeResources(closeReason: closeReason, notifyCallback: notifyCallback)
    }

    // MARK: - Private

    private func handleReadable() {
        guard !isClosed, fd >= 0 else { return }

        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &chunk, chunk.count)
            if n > 0 {
                if hasDecodedRequest {
                    // Ignore extra trailing bytes once a request has already been accepted.
                    continue
                }
                if buffer.count + n > maxRequestBytes {
                    sendAndClose(
                        response: AgentHookResponse(id: "", decision: .passthrough, reason: "payload_too_large"),
                        closeReason: .malformedRequest,
                        notifyCallback: false
                    )
                    return
                }
                buffer.append(contentsOf: chunk.prefix(n))

                if let newlineIndex = buffer.firstIndex(of: 0x0A) {
                    let payload = buffer.prefix(upTo: newlineIndex)
                    processPayload(Data(payload))
                    return
                }
                // Also support single JSON objects sent without a trailing newline or EOF.
                if let request = tryDecodeCompleteJSONObject(buffer) {
                    acceptDecodedRequest(request)
                    return
                }
            } else if n == 0 {
                if !hasDecodedRequest {
                    clientHalfClosedWrite = true
                    if buffer.isEmpty {
                        closeResources(closeReason: .clientDisconnected, notifyCallback: false)
                    } else {
                        // Suspend before enqueueing so kqueue's level-triggered EV_EOF never spin-loops.
                        suspendReadSourceIfNeeded()
                        processPayload(buffer)
                    }
                } else {
                    // Request already accepted; peer half-closed write (SHUT_WR). Suspend to avoid EV_EOF spin.
                    clientHalfClosedWrite = true
                    suspendReadSourceIfNeeded()
                }
                return
            } else {
                let err = errno
                if err == EINTR { continue }
                if err == EAGAIN || err == EWOULDBLOCK { return }
                closeResources(closeReason: .clientDisconnected, notifyCallback: hasDecodedRequest)
                return
            }
        }
    }

    private func processPayload(_ data: Data) {
        do {
            let request = try JSONDecoder().decode(AgentHookRequest.self, from: data)
            acceptDecodedRequest(request)
        } catch {
            sendAndClose(
                response: AgentHookResponse(
                    id: "",
                    decision: .passthrough,
                    reason: AgentHookCloseReason.malformedRequest.rawValue
                ),
                closeReason: .malformedRequest,
                notifyCallback: false
            )
        }
    }

    private func tryDecodeCompleteJSONObject(_ data: Data) -> AgentHookRequest? {
        guard let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              text.hasPrefix("{"),
              text.hasSuffix("}"),
              let trimmedData = text.data(using: .utf8) else {
            return nil
        }
        return try? JSONDecoder().decode(AgentHookRequest.self, from: trimmedData)
    }

    private func acceptDecodedRequest(_ request: AgentHookRequest) {
        hasDecodedRequest = true
        buffer.removeAll(keepingCapacity: false)
        // Single-request/single-response protocol: suspend further reads once decoded so
        // peer SHUT_WR / EV_EOF never spin-loops or races before the user decides.
        suspendReadSourceIfNeeded()
        cancelTimer()
        onDecodedRequest?(request)
    }

    private func suspendReadSourceIfNeeded() {
        guard let source = readSource, !isReadSourceSuspended else { return }
        isReadSourceSuspended = true
        source.suspend()
    }

    private func cancelReadSourceCleanly() {
        if let source = readSource {
            readSource = nil
            fd = -1
            if isReadSourceSuspended {
                isReadSourceSuspended = false
                source.resume()
            }
            source.cancel()
        } else if fd >= 0 {
            Darwin.close(fd)
            fd = -1
        }
    }

    private func scheduleTimer(after seconds: TimeInterval, handler: @escaping () -> Void) {
        cancelTimer()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let nanos = Int64(max(0.05, seconds) * 1_000_000_000)
        timer.schedule(deadline: .now() + .nanoseconds(Int(min(nanos, Int64(Int.max)))), leeway: .milliseconds(25))
        timer.setEventHandler(handler: handler)
        deadlineTimer = timer
        timer.resume()
    }

    private func cancelTimer() {
        if let timer = deadlineTimer {
            deadlineTimer = nil
            timer.cancel()
        }
    }

    private func closeResources(closeReason: AgentHookCloseReason, notifyCallback: Bool) {
        guard !isClosed else { return }
        isClosed = true

        cancelTimer()

        let closedRequestID = activeRequestID
        let closedCallback = onClosed
        onDecodedRequest = nil
        onClosed = nil
        buffer.removeAll(keepingCapacity: false)

        cancelReadSourceCleanly()

        if notifyCallback {
            closedCallback?(closedRequestID, closeReason)
        } else {
            // Still let the server drop this connection from its tracking map without firing external close events.
            closedCallback?(nil, closeReason)
        }
    }
}
