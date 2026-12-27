import Darwin
import Foundation
import Synchronization

public final class HelperSocketServer: Sendable {
    public typealias Handler = @Sendable (Data) async -> Data

    private struct State {
        var generation = 0
        var isRunning = false
        var handlers: [Int32: Task<Void, Never>?] = [:]

        func isCurrent(_ candidate: Int) -> Bool {
            isRunning && generation == candidate
        }
    }

    private let path: String
    private let handler: Handler
    private let state = Mutex(State())

    public init(socketPath: String, handler: @escaping Handler) {
        path = socketPath
        self.handler = handler
    }

    public func start() throws(HelperSocketError) {
        guard !state.withLock({ $0.isRunning }) else { return }
        let address = try HelperSocketIO.address(for: path)
        try prepareDirectory()
        try removeStaleSocket(address: address)
        let descriptor = try HelperSocketIO.makeSocket()
        var bound = address
        let result = withUnsafePointer(to: &bound) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0, chmod(path, 0o600) == 0, listen(descriptor, 8) == 0 else {
            let message = String(cString: strerror(errno))
            close(descriptor)
            unlink(path)
            throw .system(message)
        }
        let generation = state.withLock { state in
            state.isRunning = true
            state.generation += 1
            return state.generation
        }
        Thread.detachNewThread { [self] in acceptLoop(descriptor, generation: generation) }
    }

    public func stop() {
        let wasRunning = state.withLock { state -> Bool in
            guard state.isRunning else { return false }
            state.isRunning = false
            for (connection, handler) in state.handlers {
                handler?.cancel()
                shutdown(connection, SHUT_RDWR)
            }
            return true
        }
        guard wasRunning else { return }
        unlink(path)
    }

    private func prepareDirectory() throws(HelperSocketError) {
        let directory = URL(fileURLWithPath: path).deletingLastPathComponent().path
        do {
            try FileManager.default.createDirectory(
                atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory)
        } catch {
            throw .system(error.localizedDescription)
        }
    }

    private func removeStaleSocket(address: sockaddr_un) throws(HelperSocketError) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        guard (info.st_mode & S_IFMT) == S_IFSOCK else { throw .notASocket }
        let probe = try HelperSocketIO.makeSocket()
        defer { close(probe) }
        if HelperSocketIO.connect(descriptor: probe, to: address) == 0 { throw .alreadyRunning }
        unlink(path)
    }

    private func acceptLoop(_ listener: Int32, generation: Int) {
        defer { close(listener) }
        var failures = AcceptBackoff()
        while state.withLock({ $0.isCurrent(generation) }) {
            var pollDescriptor = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
            guard poll(&pollDescriptor, 1, 250) > 0 else { continue }
            let connection = accept(listener, nil, nil)
            guard connection >= 0 else {
                failures.recordFailure()
                guard state.withLock({ $0.isCurrent(generation) }) else { break }
                Thread.sleep(forTimeInterval: failures.delay)
                continue
            }
            failures.reset()
            admit(connection, generation: generation)
        }
    }

    private func admit(_ connection: Int32, generation: Int) {
        guard HelperPeer.isSameUser(descriptor: connection) else {
            close(connection)
            return
        }
        let admitted = state.withLock { state -> Bool? in
            guard state.isCurrent(generation) else { return nil }
            guard state.handlers.count < HelperLimits.maximumConnections else { return false }
            state.handlers.updateValue(nil, forKey: connection)
            return true
        }
        guard admitted == true else {
            if admitted == false {
                HelperSocketIO.writeAll(descriptor: connection, data: HelperCodec.encode(.failure("Beth is busy. Try again.")))
            }
            close(connection)
            return
        }
        Thread.detachNewThread { [self] in serve(connection, generation: generation) }
    }

    private func serve(_ connection: Int32, generation: Int) {
        HelperSocketIO.setTimeouts(descriptor: connection, seconds: HelperLimits.serverReadTimeoutSeconds)
        let deadline = Date().addingTimeInterval(TimeInterval(HelperLimits.serverReadTimeoutSeconds))
        guard let request = HelperSocketIO.readRequest(descriptor: connection, limit: HelperLimits.maximumRequestBytes, deadline: deadline) else {
            finish(connection)
            return
        }
        let isAccepted = state.withLock { state -> Bool in
            guard state.isCurrent(generation) else { return false }
            state.handlers[connection] = Task { [self, handler] in
                let reply = await handler(request)
                Thread.detachNewThread { [self] in respond(reply, on: connection, generation: generation) }
            }
            return true
        }
        if !isAccepted { finish(connection) }
    }

    private func respond(_ reply: Data, on connection: Int32, generation: Int) {
        if state.withLock({ $0.isCurrent(generation) }) {
            HelperSocketIO.writeAll(descriptor: connection, data: reply)
        }
        finish(connection)
    }

    private func finish(_ connection: Int32) {
        state.withLock { state in
            state.handlers.removeValue(forKey: connection)
            close(connection)
        }
    }
}
