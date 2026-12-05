import Foundation
import Synchronization
import Testing

@testable import BethCore

final class FakeTokenSource: McpAccessTokenSource {
    private let state: Mutex<(current: String?, refreshCalls: Int)>
    private let fresh: Result<String, McpAuthError>

    init(current: String?, fresh: Result<String, McpAuthError>) {
        state = Mutex((current, 0))
        self.fresh = fresh
    }

    var refreshCalls: Int { state.withLock { $0.refreshCalls } }

    func accessToken() async throws -> String? { state.withLock { $0.current } }

    func storedAccessToken() async -> String? { state.withLock { $0.current } }

    func refreshedAccessToken(rejecting token: String) async throws -> String {
        let value = try fresh.get()
        state.withLock {
            $0.refreshCalls += 1
            $0.current = value
        }
        return value
    }
}

struct McpHttpTransportAuthTests {
    private static func configuration() -> URLSessionConfiguration {
        let configuration = HardenedSession.configuration()
        configuration.protocolClasses = [StubProtocol.self]
        return configuration
    }

    private func tester() -> McpConnectionTester {
        McpConnectionTester(sessionConfiguration: { Self.configuration() })
    }

    private func spec(host: String, headers: [String: String] = [:], source: (any McpAccessTokenSource)?) throws -> McpTestRequest {
        .http(McpHttpSpec(url: try #require(URL(string: "https://\(host)/mcp")), headers: headers, tokenSource: source))
    }

    private static let challenge = #"Bearer resource_metadata="https://mcp.example.com/.well-known/oauth-protected-resource", scope="read""#

    private static func answer(_ recorded: RecordedRequest, requiredToken: String?) -> StubExchange {
        if let requiredToken, recorded.headers["Authorization"] != "Bearer \(requiredToken)" {
            return StubExchange(status: 401, headers: ["WWW-Authenticate": challenge], body: "")
        }
        if recorded.body.contains("\"method\":\"initialize\"") {
            return StubExchange(
                status: 200, headers: ["Content-Type": "application/json"],
                body: #"{"jsonrpc":"2.0","id":1,"result":{"serverInfo":{"name":"remote","version":"9"}}}"#)
        }
        if recorded.body.contains("\"method\":\"tools/list\"") {
            return StubExchange(
                status: 200, headers: ["Content-Type": "application/json"], body: #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"one"}]}}"#)
        }
        return StubExchange(status: 202, headers: [:], body: "")
    }

    @Test func addsTheBearerTokenToServerRequests() async throws {
        let host = "bearer.example.com"
        let seen = Mutex<[RecordedRequest]>([])
        StubProtocol.register(host: host) { recorded in
            seen.withLock { $0.append(recorded) }
            return Self.answer(recorded, requiredToken: "access-1")
        }
        let outcome = await tester().test(try spec(host: host, source: FakeTokenSource(current: "access-1", fresh: .success("unused"))))
        #expect(outcome == .success(McpServerSummary(serverName: "remote", serverVersion: "9", toolCount: 1, toolNames: ["one"])))
        let requests = seen.withLock { $0 }
        try #require(requests.count == 3)
        #expect(requests.allSatisfy { $0.headers["Authorization"] == "Bearer access-1" })
    }

    @Test func retriesOnceWithARefreshedToken() async throws {
        let host = "retry.example.com"
        let seen = Mutex<[RecordedRequest]>([])
        StubProtocol.register(host: host) { recorded in
            seen.withLock { $0.append(recorded) }
            return Self.answer(recorded, requiredToken: "access-2")
        }
        let source = FakeTokenSource(current: "access-1", fresh: .success("access-2"))
        let outcome = await tester().test(try spec(host: host, source: source))
        guard case .success = outcome else {
            Issue.record("expected success, got \(outcome)")
            return
        }
        #expect(source.refreshCalls == 1)
        let tokens = seen.withLock { $0 }.map { $0.headers["Authorization"] }
        #expect(tokens.first == "Bearer access-1")
        #expect(tokens.dropFirst().allSatisfy { $0 == "Bearer access-2" })
    }

    @Test func stillUnauthorizedAfterTheRetryNeedsLogin() async throws {
        let host = "still401.example.com"
        let count = Mutex(0)
        StubProtocol.register(host: host) { recorded in
            count.withLock { $0 += 1 }
            return Self.answer(recorded, requiredToken: "never")
        }
        let source = FakeTokenSource(current: "access-1", fresh: .success("access-2"))
        let outcome = await tester().test(try spec(host: host, source: source))
        #expect(outcome == .failure(message: "This server needs a login.", standardErrorTail: nil))
        #expect(count.withLock { $0 } == 2)
        #expect(source.refreshCalls == 1)
    }

    @Test func failedRefreshNeedsLoginWithoutRetry() async throws {
        let host = "norefresh.example.com"
        let count = Mutex(0)
        StubProtocol.register(host: host) { recorded in
            count.withLock { $0 += 1 }
            return Self.answer(recorded, requiredToken: "never")
        }
        let source = FakeTokenSource(current: "access-1", fresh: .failure(.needsLogin))
        let outcome = await tester().test(try spec(host: host, source: source))
        #expect(outcome == .failure(message: "This server needs a login.", standardErrorTail: nil))
        #expect(count.withLock { $0 } == 1)
    }

    @Test func unauthorizedWithoutATokenCarriesTheChallenge() async throws {
        let host = "notoken.example.com"
        StubProtocol.register(host: host) { recorded in Self.answer(recorded, requiredToken: "never") }
        let transport = McpHttpTransport(
            spec: McpHttpSpec(
                url: try #require(URL(string: "https://\(host)/mcp")), headers: [:],
                tokenSource: FakeTokenSource(current: nil, fresh: .failure(.needsLogin))),
            configuration: Self.configuration())
        let expected = McpAuthChallenge(
            resourceMetadata: URL(string: "https://mcp.example.com/.well-known/oauth-protected-resource"), scope: "read")
        await #expect(throws: McpTestError.needsLogin(expected)) { try await transport.send(Data("{}".utf8), expectingResponseTo: 1) }
        await transport.close()
    }

    @Test func aStaticAuthorizationHeaderWins() async throws {
        let host = "static.example.com"
        let seen = Mutex<[RecordedRequest]>([])
        StubProtocol.register(host: host) { recorded in
            seen.withLock { $0.append(recorded) }
            return Self.answer(recorded, requiredToken: "never")
        }
        let source = FakeTokenSource(current: "access-1", fresh: .success("access-2"))
        let outcome = await tester().test(try spec(host: host, headers: ["authorization": "Bearer static-token"], source: source))
        #expect(outcome == .failure(message: "The server answered with HTTP 401 Unauthorized.", standardErrorTail: nil))
        let requests = seen.withLock { $0 }
        #expect(requests.count == 1)
        #expect(requests[0].headers["Authorization"] == "Bearer static-token" || requests[0].headers["authorization"] == "Bearer static-token")
        #expect(source.refreshCalls == 0)
    }

    @Test func neverSendsATokenOverPlainHttpToARemoteHost() async throws {
        let host = "plain.example.com"
        let seen = Mutex<[RecordedRequest]>([])
        StubProtocol.register(host: host) { recorded in
            seen.withLock { $0.append(recorded) }
            return Self.answer(recorded, requiredToken: nil)
        }
        let source = FakeTokenSource(current: "access-1", fresh: .success("access-2"))
        let url = try #require(URL(string: "http://\(host)/mcp"))
        let outcome = await tester().test(.http(McpHttpSpec(url: url, headers: [:], tokenSource: source)))
        guard case .success = outcome else {
            Issue.record("expected success")
            return
        }
        #expect(seen.withLock { $0 }.allSatisfy { $0.headers["Authorization"] == nil })
    }

    @Test func errorMessagesDoNotContainTheToken() async throws {
        let host = "leak.example.com"
        StubProtocol.register(host: host) { _ in StubExchange(status: 500, headers: [:], body: "access-1") }
        let outcome = await tester().test(try spec(host: host, source: FakeTokenSource(current: "access-1", fresh: .success("x"))))
        guard case .failure(let message, _) = outcome else {
            Issue.record("expected failure")
            return
        }
        #expect(!message.contains("access-1"))
    }
}
