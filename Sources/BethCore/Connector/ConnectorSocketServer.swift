import Darwin
import Foundation
import Synchronization

public enum ConnectorServerError: Error, Equatable, Sendable {
    case portInUse
    case system(String)
}

public struct ConnectorListening: Equatable, Sendable {
    public var address: String
    public var port: Int
}

public final class ConnectorSocketServer: Sendable {
    public typealias Handler = @Sendable (ConnectorHttpRequest) async -> ConnectorHttpResponse
    public typealias Admission = @Sendable (ConnectorHttpRequest) -> Bool

    private let requestedPort: UInt16
    private let handler: Handler
    private let admits: Admission
    private let isRunning = Mutex(false)
    private let activeConnections = Mutex(0)
    private let headerPhaseConnections = Mutex(0)
    private let loopExited = DispatchSemaphore(value: 0)

    public init(port: UInt16, admits: @escaping Admission = { _ in true }, handler: @escaping Handler) {
        requestedPort = port
        self.admits = admits
        self.handler = handler
    }

    public func start() throws(ConnectorServerError) -> ConnectorListening {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw .system(String(cString: strerror(errno))) }
        var enabled: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &enabled, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = requestedPort.bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0, listen(descriptor, 16) == 0 else {
            let code = errno
            close(descriptor)
            throw code == EADDRINUSE ? .portInUse : .system(String(cString: strerror(code)))
        }
        let listening = ConnectorListening(address: ConnectorLimits.loopbackAddress, port: Self.port(of: descriptor))
        isRunning.withLock { $0 = true }
        Thread.detachNewThread { [self] in acceptLoop(descriptor) }
        return listening
    }

    public func stop() {
        let wasRunning = isRunning.withLock { running -> Bool in
            defer { running = false }
            return running
        }
        guard wasRunning else { return }
        _ = loopExited.wait(timeout: .now() + 2)
    }

    private static func port(of descriptor: Int32) -> Int {
        var address = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        return result == 0 ? Int(UInt16(bigEndian: address.sin_port)) : 0
    }

    private func acceptLoop(_ listener: Int32) {
        defer {
            close(listener)
            loopExited.signal()
        }
        var failures = AcceptBackoff()
        while isRunning.withLock({ $0 }) {
            var pollDescriptor = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
            guard poll(&pollDescriptor, 1, 100) > 0 else { continue }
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
        let admitted = activeConnections.withLock { count -> Bool in
            guard count < ConnectorLimits.maximumConnections else { return false }
            let hasHeaderSlot = headerPhaseConnections.withLock { pending -> Bool in
                guard pending < ConnectorLimits.maximumHeaderPhaseConnections else { return false }
                pending += 1
                return true
            }
            guard hasHeaderSlot else { return false }
            count += 1
            return true
        }
        guard admitted else {
            HelperSocketIO.writeAll(descriptor: connection, data: ConnectorHttpResponse.empty(status: 503).serialized())
            close(connection)
            return
        }
        Thread.detachNewThread { [self] in serve(connection) }
    }

    private enum ReadOutcome {
        case closed
        case reply(ConnectorHttpResponse)
        case request(ConnectorHttpRequest)
    }

    private func serve(_ connection: Int32) {
        switch readRequest(connection) {
        case .closed: finish(connection)
        case .reply(let response): reply(response, on: connection)
        case .request(let request): dispatch(request, on: connection)
        }
    }

    private func readRequest(_ connection: Int32) -> ReadOutcome {
        HelperSocketIO.setTimeouts(descriptor: connection, seconds: 1)
        let start = Date()
        var deadline = start.addingTimeInterval(TimeInterval(ConnectorLimits.headerTimeoutSeconds))
        var holdsHeaderSlot = true
        defer { if holdsHeaderSlot { headerPhaseConnections.withLock { $0 -= 1 } } }
        var received = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while Date() < deadline {
            let count = read(connection, &buffer, buffer.count)
            if count < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard count > 0 else { return .closed }
            received.append(contentsOf: buffer[0..<count])
            if holdsHeaderSlot, received.range(of: Data("\r\n\r\n".utf8)) != nil {
                holdsHeaderSlot = false
                headerPhaseConnections.withLock { $0 -= 1 }
                deadline = start.addingTimeInterval(TimeInterval(ConnectorLimits.readTimeoutSeconds))
                if let head = ConnectorHttpParser.head(received), !admits(head) { return .request(head) }
            }
            switch ConnectorHttpParser.parse(received) {
            case .incomplete: continue
            case .rejected(let status): return .reply(.empty(status: status))
            case .complete(let request): return .request(request)
            }
        }
        return .reply(.empty(status: 408))
    }

    private func dispatch(_ request: ConnectorHttpRequest, on connection: Int32) {
        let handler = handler
        Task {
            let response = await handler(request)
            Thread.detachNewThread { [self] in reply(response, on: connection) }
        }
    }

    private func reply(_ response: ConnectorHttpResponse, on connection: Int32) {
        HelperSocketIO.writeAll(descriptor: connection, data: response.serialized())
        finish(connection)
    }

    private func finish(_ connection: Int32) {
        close(connection)
        activeConnections.withLock { $0 -= 1 }
    }
}
