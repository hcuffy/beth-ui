import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class TimeoutProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
    }

    override func stopLoading() {}
}

private final class TimeoutLog: Sendable {
    private let values = Mutex<[TimeInterval]>([])

    var all: [TimeInterval] { values.withLock { $0 } }

    func record(_ timeout: TimeInterval) { values.withLock { $0.append(timeout) } }
}

@Suite(.serialized)
struct McpHttpTransportHardeningTests {
    private static func configuration(timeout: TimeInterval = HardenedSession.requestTimeout) -> URLSessionConfiguration {
        let configuration = HardenedSession.configuration(timeout: timeout)
        configuration.protocolClasses = [StubProtocol.self]
        return configuration
    }

    private static func answer(_ recorded: RecordedRequest, delay: TimeInterval = 0) -> StubExchange {
        let json = ["Content-Type": "application/json"]
        if recorded.body.contains("\"method\":\"initialize\"") {
            return StubExchange(
                status: 200, headers: json.merging(["Mcp-Session-Id": "session-1"]) { $1 },
                body: #"{"jsonrpc":"2.0","id":1,"result":{"serverInfo":{"name":"remote","version":"9"}}}"#)
        }
        if recorded.body.contains("\"method\":\"tools/list\"") {
            return StubExchange(status: 200, headers: json, body: #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"one"}]}}"#)
        }
        if recorded.body.contains("\"method\":\"tools/call\"") {
            return StubExchange(
                status: 200, headers: json, body: #"{"jsonrpc":"2.0","id":3,"result":{"content":[{"type":"text","text":"done"}]}}"#,
                delay: delay)
        }
        return StubExchange(status: 202, headers: [:], body: "")
    }

    private func deleteRequest(host: String, headers: [String: String] = [:], source: (any McpAccessTokenSource)?) async throws -> RecordedRequest? {
        let seen = Mutex<[RecordedRequest]>([])
        StubProtocol.register(host: host) { recorded in
            seen.withLock { $0.append(recorded) }
            return Self.answer(recorded)
        }
        let spec = McpHttpSpec(url: try #require(URL(string: "https://\(host)/mcp")), headers: headers, tokenSource: source)
        let tester = McpConnectionTester(sessionConfiguration: { Self.configuration() })
        _ = await tester.test(.http(spec))
        return seen.withLock { $0 }.first { $0.method == "DELETE" }
    }

    @Test func theSessionDeleteCarriesTheStoredBearerToken() async throws {
        let source = FakeTokenSource(current: "access-1", fresh: .success("unused"))
        let delete = try #require(try await deleteRequest(host: "delete1.example.com", source: source))
        #expect(delete.headers["Authorization"] == "Bearer access-1")
        #expect(source.refreshCalls == 0)
    }

    @Test func theSessionDeleteSendsNoTokenWithoutAUsableOne() async throws {
        let source = FakeTokenSource(current: nil, fresh: .success("unused"))
        let delete = try #require(try await deleteRequest(host: "delete2.example.com", source: source))
        #expect(delete.headers["Authorization"] == nil)
        #expect(source.refreshCalls == 0)
    }

    @Test func theSessionDeleteKeepsAStaticAuthorizationHeader() async throws {
        let source = FakeTokenSource(current: "access-1", fresh: .success("unused"))
        let delete = try #require(try await deleteRequest(host: "delete3.example.com", headers: ["Authorization": "Bearer static"], source: source))
        #expect(delete.headers["Authorization"] == "Bearer static")
    }

    @Test func theSessionDeleteWithoutATokenSourceSendsNoAuthorization() async throws {
        let delete = try #require(try await deleteRequest(host: "delete4.example.com", source: nil))
        #expect(delete.headers["Authorization"] == nil)
    }

    @Test func configurationTakesATimeout() {
        #expect(HardenedSession.configuration().timeoutIntervalForRequest == 10)
        #expect(HardenedSession.configuration().timeoutIntervalForResource == 10)
        #expect(HardenedSession.configuration(timeout: 65).timeoutIntervalForRequest == 65)
        #expect(HardenedSession.configuration(timeout: 65).timeoutIntervalForResource == 65)
    }

    @Test func aUrlSessionTimeoutIsReportedWithTheConfiguredSeconds() async throws {
        let configuration = HardenedSession.configuration(timeout: 7)
        configuration.protocolClasses = [TimeoutProtocol.self]
        let transport = McpHttpTransport(
            spec: McpHttpSpec(url: try #require(URL(string: "https://timeout.example.com/mcp")), headers: [:]), configuration: configuration,
            requestTimeout: 7)
        await #expect(throws: McpTestError.timedOut(seconds: 7)) { try await transport.send(Data("{}".utf8), expectingResponseTo: 1) }
        await transport.close()
    }

    @Test func closingTwiceAfterASessionStartedIsSafeAndLaterSendsFail() async throws {
        let host = "doubleclose.example.com"
        StubProtocol.register(host: host) { _ in
            StubExchange(
                status: 200, headers: ["Content-Type": "application/json", "mcp-session-id": "session-1"],
                body: #"{"jsonrpc":"2.0","id":1,"result":{}}"#)
        }
        let transport = McpHttpTransport(
            spec: McpHttpSpec(url: try #require(URL(string: "https://\(host)/mcp")), headers: [:]), configuration: Self.configuration())
        _ = try await transport.send(Data(#"{"jsonrpc":"2.0","id":1,"method":"ping"}"#.utf8), expectingResponseTo: 1)
        await transport.close()
        await transport.close()
        await #expect(throws: McpTestError.transport("The connection is closed.")) {
            try await transport.send(Data("{}".utf8), expectingResponseTo: 1)
        }
    }

    private func client(host: String, callTimeout: Duration, requested: TimeoutLog) throws -> McpClient {
        var configuration = McpClientConfiguration()
        configuration.callTimeout = callTimeout
        configuration.restartBackoff = [.milliseconds(1)]
        configuration.sessionConfiguration = { timeout in
            requested.record(timeout)
            return Self.configuration(timeout: timeout)
        }
        let spec = McpHttpSpec(url: try #require(URL(string: "https://\(host)/mcp")), headers: [:])
        return McpClient(endpoint: .http(spec), configuration: configuration)
    }

    @Test func httpToolCallsUseTheCallTimeoutForTheSession() async throws {
        let host = "longcall.example.com"
        StubProtocol.register(host: host) { Self.answer($0) }
        let requested = TimeoutLog()
        let client = try client(host: host, callTimeout: .seconds(60), requested: requested)
        _ = try await client.connect()
        #expect(requested.all.allSatisfy { $0 >= 60 })
        #expect(try await client.callTool(McpToolCall(name: "one")) == "done")
        await client.shutdown()
    }

    @Test func aSlowHttpToolCallTimesOutWithTheConfiguredSecondsAndTheNextCallWorks() async throws {
        let host = "slowcall.example.com"
        let calls = Mutex(0)
        StubProtocol.register(host: host) { recorded in
            let isCall = recorded.body.contains("\"method\":\"tools/call\"")
            let count =
                isCall
                ? calls.withLock { value -> Int in
                    value += 1
                    return value
                } : 0
            return Self.answer(recorded, delay: count == 1 ? 3 : 0)
        }
        let client = try client(host: host, callTimeout: .seconds(2), requested: TimeoutLog())
        await #expect(throws: McpTestError.timedOut(seconds: 2)) { try await client.callTool(McpToolCall(name: "one")) }
        #expect(await !client.hasActiveSession)
        #expect(try await client.callTool(McpToolCall(name: "one")) == "done")
        await client.shutdown()
    }
}
