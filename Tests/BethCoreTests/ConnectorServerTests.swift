import Darwin
import Foundation
import Testing

@testable import BethCore

struct ConnectorServerTests {
    private func send(_ bytes: Data, port: Int, closeWriting: Bool = false) -> String? {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(port).bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard connected == 0 else { return nil }
        var timeout = timeval(tv_sec: 60, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        HelperSocketIO.writeAll(descriptor: descriptor, data: bytes)
        if closeWriting { shutdown(descriptor, SHUT_WR) }
        return HelperSocketIO.readAll(descriptor: descriptor, limit: 1_000_000).map { String(decoding: $0, as: UTF8.self) }
    }

    private func makeGateway() -> ConnectorGateway {
        ConnectorGateway(
            dependencies: ConnectorGatewayDependencies(
                token: { ConnectorFixtures.token }, config: { ConnectorFixtures.config() }, tools: FakeConnectorTools(),
                log: LogRecorder().sink))
    }

    private func http(_ body: Data, token: String? = ConnectorFixtures.token) -> Data {
        let auth = token.map { "Authorization: Bearer \($0)\r\n" } ?? ""
        return Data("POST /mcp HTTP/1.1\r\nHost: 127.0.0.1\r\n\(auth)Content-Type: application/json\r\nContent-Length: \(body.count)\r\n\r\n".utf8)
            + body
    }

    @Test func bindsToLoopbackOnlyAndAnswersAnMcpRequest() async throws {
        let gateway = makeGateway()
        let server = ConnectorSocketServer(port: 0) { await gateway.handle($0) }
        let listening: ConnectorListening
        do { listening = try server.start() } catch { return }
        defer { server.stop() }
        #expect(listening.address == "127.0.0.1")
        #expect(listening.port > 0)
        let reply = try #require(await BlockingWork.run { send(http(ConnectorFixtures.body("initialize")), port: listening.port) })
        #expect(reply.hasPrefix("HTTP/1.1 200 OK"))
        #expect(reply.contains("Mcp-Session-Id: "))
        #expect(reply.contains("\"name\":\"Beth\""))
    }

    @Test func refusesWithoutTokenAndRejectsBadRequests() async throws {
        let gateway = makeGateway()
        let server = ConnectorSocketServer(port: 0) { await gateway.handle($0) }
        let listening: ConnectorListening
        do { listening = try server.start() } catch { return }
        defer { server.stop() }
        let port = listening.port
        let unauthorized = await BlockingWork.run { send(http(ConnectorFixtures.body("ping"), token: nil), port: port) }
        #expect(unauthorized?.hasPrefix("HTTP/1.1 401") == true)
        #expect(unauthorized?.contains("WWW-Authenticate: Bearer") == true)
        let garbage = await BlockingWork.run { send(Data("GARBAGE\r\n\r\n".utf8), port: port) }
        #expect(garbage?.hasPrefix("HTTP/1.1 400") == true)
        let chunked = await BlockingWork.run { send(Data("POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n".utf8), port: port) }
        #expect(chunked?.hasPrefix("HTTP/1.1 411") == true)
        let oversized = await BlockingWork.run { send(Data("POST /mcp HTTP/1.1\r\nContent-Length: 70000\r\n\r\n".utf8), port: port) }
        #expect(oversized?.hasPrefix("HTTP/1.1 413") == true)
    }

    @Test func refusesAMissingTokenBeforeWaitingForTheBody() async throws {
        let gateway = makeGateway()
        let server = ConnectorSocketServer(port: 0, admits: gateway.admitsHeaders) { await gateway.handle($0) }
        let listening: ConnectorListening
        do { listening = try server.start() } catch { return }
        defer { server.stop() }
        let port = listening.port
        let headersOnly = Data("POST /mcp HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Length: 1000\r\n\r\n".utf8)
        let unauthorized = await BlockingWork.run { send(headersOnly, port: port) }
        #expect(unauthorized?.hasPrefix("HTTP/1.1 401") == true)
        let authorized = await BlockingWork.run { send(http(ConnectorFixtures.body("initialize")), port: port) }
        #expect(authorized?.hasPrefix("HTTP/1.1 200 OK") == true)
    }

    @Test func aStoppedServerStartsAgainOnAPortTheSystemHandsOut() async throws {
        let gateway = makeGateway()
        let server = ConnectorSocketServer(port: 0) { await gateway.handle($0) }
        for round in 1...2 {
            let listening: ConnectorListening
            do { listening = try server.start() } catch { return }
            let port = listening.port
            let reply = await BlockingWork.run { send(http(ConnectorFixtures.body("initialize")), port: port) }
            #expect(reply?.hasPrefix("HTTP/1.1 200") == true, "round \(round)")
            server.stop()
        }
    }

    @Test func aSecondServerOnTheSamePortReportsPortInUse() throws {
        let gateway = makeGateway()
        let first = ConnectorSocketServer(port: 0) { await gateway.handle($0) }
        let listening: ConnectorListening
        do { listening = try first.start() } catch { return }
        defer { first.stop() }
        let second = ConnectorSocketServer(port: UInt16(listening.port)) { await gateway.handle($0) }
        #expect(throws: ConnectorServerError.portInUse) { try second.start() }
    }
}
