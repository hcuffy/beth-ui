import Foundation
import Synchronization
import Testing

@testable import BethCore

struct StubExchange: Sendable {
    var status: Int
    var headers: [String: String]
    var body: String
    var delay: TimeInterval = 0
}

struct RecordedRequest: Sendable {
    var method: String
    var headers: [String: String]
    var body: String
}

private struct UncheckedSendableBox<Value>: @unchecked Sendable {
    let value: Value

    init(_ value: Value) { self.value = value }
}

final class StubProtocol: URLProtocol {
    typealias Handler = @Sendable (RecordedRequest) -> StubExchange

    private static let handlers = Mutex<[String: Handler]>([:])

    static func register(host: String, handler: @escaping Handler) {
        handlers.withLock { $0[host] = handler }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host, let handler = Self.handlers.withLock({ $0[host] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        var bodyData = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                bodyData.append(contentsOf: buffer[0..<count])
            }
            stream.close()
        }
        let recorded = RecordedRequest(
            method: request.httpMethod ?? "", headers: request.allHTTPHeaderFields ?? [:], body: String(decoding: bodyData, as: UTF8.self))
        let exchange = handler(recorded)
        guard let response = HTTPURLResponse(url: url, statusCode: exchange.status, httpVersion: "HTTP/1.1", headerFields: exchange.headers)
        else { return }
        let box = UncheckedSendableBox(self)
        let deliver: @Sendable () -> Void = {
            let loader = box.value
            loader.client?.urlProtocol(loader, didReceive: response, cacheStoragePolicy: .notAllowed)
            loader.client?.urlProtocol(loader, didLoad: Data(exchange.body.utf8))
            loader.client?.urlProtocolDidFinishLoading(loader)
        }
        if exchange.delay > 0 {
            DispatchQueue.global().asyncAfter(deadline: .now() + exchange.delay, execute: deliver)
        } else {
            deliver()
        }
    }

    override func stopLoading() {}
}

struct McpHttpTransportTests {
    private static func configuration() -> URLSessionConfiguration {
        let configuration = HardenedSession.configuration()
        configuration.protocolClasses = [StubProtocol.self]
        return configuration
    }

    private func tester() -> McpConnectionTester {
        McpConnectionTester(sessionConfiguration: { Self.configuration() })
    }

    private func request(host: String, headers: [String: String] = [:]) throws -> McpTestRequest {
        .http(McpHttpSpec(url: try #require(URL(string: "https://\(host)/mcp")), headers: headers))
    }

    @Test func jsonResponsesCarrySessionIdAndHeaders() async throws {
        let host = "json.example.com"
        let seen = Mutex<[RecordedRequest]>([])
        StubProtocol.register(host: host) { recorded in
            seen.withLock { $0.append(recorded) }
            if recorded.body.contains("\"method\":\"initialize\"") {
                return StubExchange(
                    status: 200, headers: ["Content-Type": "application/json", "mcp-session-id": "session-1"],
                    body: #"{"jsonrpc":"2.0","id":1,"result":{"serverInfo":{"name":"remote","version":"9"}}}"#)
            }
            if recorded.body.contains("\"method\":\"tools/list\"") {
                return StubExchange(
                    status: 200, headers: ["Content-Type": "application/json"],
                    body: #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"one"}]}}"#)
            }
            return StubExchange(status: 202, headers: [:], body: "")
        }
        let outcome = await tester().test(try request(host: host, headers: ["Authorization": "Bearer example-token"]))
        #expect(outcome == .success(McpServerSummary(serverName: "remote", serverVersion: "9", toolCount: 1, toolNames: ["one"])))
        let requests = seen.withLock { $0 }.filter { $0.method == "POST" }
        try #require(requests.count == 3)
        #expect(requests[0].headers["Accept"] == "application/json, text/event-stream")
        #expect(requests[0].headers["Authorization"] == "Bearer example-token")
        #expect(requests[0].headers["Mcp-Session-Id"] == nil)
        #expect(requests[1].headers["Mcp-Session-Id"] == "session-1")
        #expect(requests[2].headers["Mcp-Session-Id"] == "session-1")
        #expect(requests[2].headers["MCP-Protocol-Version"] == "2025-06-18")
    }

    @Test func serverSentEventResponsesAreParsed() async throws {
        let host = "sse.example.com"
        StubProtocol.register(host: host) { recorded in
            let sse = ["Content-Type": "text/event-stream"]
            if recorded.body.contains("\"method\":\"initialize\"") {
                let body =
                    "event: message\ndata: {\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"serverInfo\":{\"name\":\"streamer\",\"version\":\"1\"}}}\n\n"
                return StubExchange(status: 200, headers: sse, body: body)
            }
            if recorded.body.contains("\"method\":\"tools/list\"") {
                let body =
                    ": ping\n\ndata: {\"jsonrpc\":\"2.0\",\"method\":\"notifications/message\"}\n\n"
                    + "data: {\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"tools\":[{\"name\":\"x\"},{\"name\":\"y\"}]}}\n\n"
                return StubExchange(status: 200, headers: sse, body: body)
            }
            return StubExchange(status: 202, headers: [:], body: "")
        }
        let outcome = await tester().test(try request(host: host))
        #expect(outcome == .success(McpServerSummary(serverName: "streamer", serverVersion: "1", toolCount: 2, toolNames: ["x", "y"])))
    }

    @Test func httpErrorStatusIsReported() async throws {
        let host = "denied.example.com"
        StubProtocol.register(host: host) { _ in StubExchange(status: 401, headers: [:], body: "secret-body") }
        let outcome = await tester().test(try request(host: host))
        guard case .failure(let message, _) = outcome else {
            Issue.record("expected failure")
            return
        }
        #expect(message == "This server needs a login.")
        #expect(!message.contains("secret-body"))
    }

    @Test func oversizedJsonBodyIsRejected() async throws {
        let host = "big.example.com"
        StubProtocol.register(host: host) { _ in
            StubExchange(status: 200, headers: ["Content-Type": "application/json"], body: String(repeating: "a", count: 1_100_000))
        }
        let outcome = await tester().test(try request(host: host))
        guard case .failure(let message, _) = outcome else {
            Issue.record("expected failure")
            return
        }
        #expect(message == McpTestError.responseTooLarge.message)
    }

    @Test func aLongEventStreamAnswersAPingAndReturnsTheResult() async throws {
        let host = "ping.example.com"
        let replies = Mutex<[String]>([])
        StubProtocol.register(host: host) { recorded in
            if recorded.body.contains("\"result\":{}") {
                replies.withLock { $0.append(recorded.body) }
                return StubExchange(status: 202, headers: [:], body: "")
            }
            let notification = "data: {\"jsonrpc\":\"2.0\",\"method\":\"notifications/message\",\"params\":\""
            let flood = String(repeating: notification + String(repeating: "a", count: 200_000) + "\"}\n\n", count: 8)
            let body =
                flood + "data: {\"jsonrpc\":\"2.0\",\"id\":\"keepalive\",\"method\":\"ping\"}\n\n"
                + "data: {\"jsonrpc\":\"2.0\",\"id\":5,\"result\":{}}\n\n"
            return StubExchange(status: 200, headers: ["Content-Type": "text/event-stream"], body: body)
        }
        let spec = McpHttpSpec(url: try #require(URL(string: "https://\(host)/mcp")), headers: [:])
        let transport = McpHttpTransport(spec: spec, configuration: Self.configuration())
        let request = try JsonRpc.request(id: 5, method: "tools/call", params: McpEmptyObject())
        let response = try await transport.send(request, expectingResponseTo: 5)
        #expect(JsonRpc.responseId(of: try #require(response)) == 5)
        #expect(await waitUntil(timeout: .seconds(30)) { !replies.withLock { $0.isEmpty } })
        #expect(replies.withLock { $0.first } == #"{"id":"keepalive","jsonrpc":"2.0","result":{}}"#)
        await transport.close()
    }

    @Test func serviceTesterReportsStatusLine() async throws {
        let host = "service.example.com"
        let seen = Mutex<RecordedRequest?>(nil)
        StubProtocol.register(host: host) { recorded in
            seen.withLock { $0 = recorded }
            return StubExchange(status: 200, headers: [:], body: "{}")
        }
        let config = CustomServiceConfig(baseUrl: "https://\(host)/health", authStyle: .bearer, tokenReference: "r")
        let request = try #require(CustomServiceRequestBuilder.build(config: config, token: "example-token"))
        let result = await CustomServiceTester(sessionConfiguration: { Self.configuration() }).test(request)
        #expect(result.isSuccess)
        #expect(result.summary == "HTTP 200 OK")
        #expect(seen.withLock { $0 }?.headers["Authorization"] == "Bearer example-token")
    }
}
