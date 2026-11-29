import Darwin
import Foundation
import Synchronization

public final class HelperSocketServer: Sendable {
    public typealias Handler = @Sendable (Data) async -> Data

    private let path: String
    private let handler: Handler
    private let isRunning = Mutex(false)
    private let activeConnections = Mutex(0)
    private let queue = DispatchQueue(label: "beth.helper.socket", attributes: .concurrent)

    public init(socketPath: String, handler: @escaping Handler) {
        path = socketPath
        self.handler = handler
    }

    public func start() throws(HelperSocketError) {
        guard !isRunning.withLock({ $0 }) else { return }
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
        isRunning.withLock { $0 = true }
        queue.async { [self] in acceptLoop(descriptor) }
    }

    public func stop() {
        let wasRunning = isRunning.withLock { running -> Bool in
            defer { running = false }
            return running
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

    private func acceptLoop(_ listener: Int32) {
        defer { close(listener) }
        var failures = AcceptBackoff()
        while isRunning.withLock({ $0 }) {
            var pollDescriptor = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
            guard poll(&pollDescriptor, 1, 250) > 0 else { continue }
            let connection = accept(listener, nil, nil)
            guard connection >= 0 else {
                failures.recordFailure()
                guard isRunning.withLock({ $0 }) else { break }
                Thread.sleep(forTimeInterval: failures.delay)
                continue
            }
            failures.reset()
            admit(connection)
        }
    }

    private func admit(_ connection: Int32) {
        guard HelperPeer.isSameUser(descriptor: connection) else {
            close(connection)
            return
        }
        let admitted = activeConnections.withLock { count -> Bool in
            guard count < HelperLimits.maximumConnections else { return false }
            count += 1
            return true
        }
        guard admitted else {
            HelperSocketIO.writeAll(descriptor: connection, data: HelperCodec.encode(.failure("Beth is busy. Try again.")))
            close(connection)
            return
        }
        queue.async { [self] in serve(connection) }
    }

    private func serve(_ connection: Int32) {
        HelperSocketIO.setTimeouts(descriptor: connection, seconds: HelperLimits.serverReadTimeoutSeconds)
        let deadline = Date().addingTimeInterval(TimeInterval(HelperLimits.serverReadTimeoutSeconds))
        guard let request = HelperSocketIO.readRequest(descriptor: connection, limit: HelperLimits.maximumRequestBytes, deadline: deadline) else {
            finish(connection)
            return
        }
        let handler = handler
        Task {
            let reply = await handler(request)
            queue.async { [self] in
                HelperSocketIO.writeAll(descriptor: connection, data: reply)
                finish(connection)
            }
        }
    }

    private func finish(_ connection: Int32) {
        close(connection)
        activeConnections.withLock { $0 -= 1 }
    }
}
