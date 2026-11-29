import Darwin
import Foundation

public enum HelperClientError: Error, Equatable, Sendable {
    case notRunning
    case failed(String)
}

public enum HelperSocketClient {
    public static let retryIntervalSeconds = 0.1

    public static func send(_ request: Data, socketPath: String, waiting: TimeInterval) throws(HelperClientError) -> Data {
        let deadline = Date().addingTimeInterval(waiting)
        while true {
            do {
                return try send(request, socketPath: socketPath)
            } catch HelperClientError.notRunning where Date() < deadline {
                Thread.sleep(forTimeInterval: retryIntervalSeconds)
            }
        }
    }

    public static func send(_ request: Data, socketPath: String) throws(HelperClientError) -> Data {
        let address: sockaddr_un
        let descriptor: Int32
        do {
            address = try HelperSocketIO.address(for: socketPath)
            descriptor = try HelperSocketIO.makeSocket()
        } catch {
            throw .failed("Cannot create the connection.")
        }
        defer { close(descriptor) }
        guard HelperSocketIO.connect(descriptor: descriptor, to: address) == 0 else {
            if errno == ENOENT || errno == ECONNREFUSED { throw .notRunning }
            throw .failed(String(cString: strerror(errno)))
        }
        HelperSocketIO.setTimeouts(descriptor: descriptor, seconds: HelperLimits.clientReadTimeoutSeconds)
        HelperSocketIO.writeAll(descriptor: descriptor, data: request)
        guard let reply = HelperSocketIO.readAll(descriptor: descriptor, limit: HelperLimits.maximumResponseBytes) else {
            throw .failed("No valid answer from Beth.")
        }
        return reply
    }
}
