import Darwin
import Foundation
import Testing

@testable import BethCore

struct ConnectorSocketLimitsTests {
    private func connectSocket(port: Int) -> Int32? {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(port).bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard connected == 0 else {
            close(descriptor)
            return nil
        }
        var timeout = timeval(tv_sec: 60, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        return descriptor
    }

    private func reply(from descriptor: Int32) -> String {
        String(decoding: HelperSocketIO.readAll(descriptor: descriptor, limit: 10_000) ?? Data(), as: UTF8.self)
    }

    private func makeServer() -> ConnectorSocketServer {
        ConnectorSocketServer(port: 0) { _ in .empty(status: 204) }
    }

    @Test func silentConnectionsAreAnsweredWith408AfterTheShortHeaderDeadline() async throws {
        let server = makeServer()
        let listening: ConnectorListening
        do { listening = try server.start() } catch { return }
        defer { server.stop() }
        let (text, elapsed) = await BlockingWork.run { () -> (String, TimeInterval) in
            let started = Date()
            guard let descriptor = connectSocket(port: listening.port) else { return ("", 0) }
            defer { close(descriptor) }
            let text = reply(from: descriptor)
            return (text, Date().timeIntervalSince(started))
        }
        #expect(text.hasPrefix("HTTP/1.1 408"))
        #expect(elapsed < Double(ConnectorLimits.readTimeoutSeconds) - 2)
    }

    @Test func connectionsStillInTheHeaderPhaseAreCappedBelowTheGlobalLimit() async throws {
        let server = makeServer()
        let listening: ConnectorListening
        do { listening = try server.start() } catch { return }
        defer { server.stop() }
        let text = await BlockingWork.run { () -> String in
            let idle = (0..<ConnectorLimits.maximumHeaderPhaseConnections).compactMap { _ in connectSocket(port: listening.port) }
            defer { idle.forEach { close($0) } }
            usleep(300_000)
            guard let extra = connectSocket(port: listening.port) else { return "" }
            defer { close(extra) }
            return reply(from: extra)
        }
        #expect(text.hasPrefix("HTTP/1.1 503"))
    }

    @Test func aCompleteRequestStillWorksWhileOthersAreIdle() async throws {
        let server = makeServer()
        let listening: ConnectorListening
        do { listening = try server.start() } catch { return }
        defer { server.stop() }
        let text = await BlockingWork.run { () -> String in
            let idle = (0..<(ConnectorLimits.maximumHeaderPhaseConnections - 1)).compactMap { _ in connectSocket(port: listening.port) }
            defer { idle.forEach { close($0) } }
            usleep(300_000)
            guard let active = connectSocket(port: listening.port) else { return "" }
            defer { close(active) }
            HelperSocketIO.writeAll(descriptor: active, data: Data("GET / HTTP/1.1\r\nHost: x\r\n\r\n".utf8))
            return reply(from: active)
        }
        #expect(!text.hasPrefix("HTTP/1.1 503"))
        #expect(text.hasPrefix("HTTP/1.1"))
    }

    @Test func acceptBackoffGrowsFromFiftyMillisecondsToOneSecondAndResets() {
        var backoff = AcceptBackoff()
        #expect(backoff.delay == 0)
        backoff.recordFailure()
        #expect(backoff.delay == 0.05)
        for _ in 0..<10 { backoff.recordFailure() }
        #expect(backoff.delay == 1)
        backoff.reset()
        #expect(backoff.delay == 0)
        #expect(backoff.failureCount == 0)
    }
}
