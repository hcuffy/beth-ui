import Foundation
import Testing

@testable import BethCore

struct ConnectorMcpHandlerTests {
    private func makeHandler(_ tools: FakeConnectorTools = FakeConnectorTools()) -> ConnectorMcpHandler {
        ConnectorMcpHandler(tools: tools)
    }

    private func startSession(_ handler: ConnectorMcpHandler, version: String = "2025-06-18") async throws -> String {
        let body = ConnectorFixtures.body("initialize", params: ["protocolVersion": .string(version)])
        let result = await handler.handle(body: body, sessionId: nil, config: ConnectorFixtures.config())
        return try #require(result.response.headers["Mcp-Session-Id"])
    }

    @Test func initializeEchoesSupportedVersionAndIssuesASession() async throws {
        let handler = makeHandler()
        let result = await handler.handle(
            body: ConnectorFixtures.body("initialize", params: ["protocolVersion": .string("2025-03-26")]), sessionId: nil,
            config: ConnectorFixtures.config())
        let json = try #require(ConnectorFixtures.json(result.response))
        #expect(json["result"]?["protocolVersion"]?.stringValue == "2025-03-26")
        #expect(json["result"]?["serverInfo"]?["name"]?.stringValue == "Beth")
        #expect(json["result"]?["capabilities"]?["tools"] != nil)
        #expect(try #require(result.response.headers["Mcp-Session-Id"]).count >= 20)
        #expect(result.call == nil)
    }

    @Test func initializeFallsBackToTheLatestVersion() async throws {
        let handler = makeHandler()
        let result = await handler.handle(
            body: ConnectorFixtures.body("initialize", params: ["protocolVersion": .string("1999-01-01")]), sessionId: nil,
            config: ConnectorFixtures.config())
        #expect(ConnectorFixtures.json(result.response)?["result"]?["protocolVersion"]?.stringValue == "2025-06-18")
    }

    @Test func otherMethodsNeedAValidSession() async throws {
        let handler = makeHandler()
        let missing = await handler.handle(body: ConnectorFixtures.body("ping"), sessionId: nil, config: ConnectorFixtures.config())
        #expect(missing.response.status == 400)
        let unknown = await handler.handle(body: ConnectorFixtures.body("ping"), sessionId: "nope", config: ConnectorFixtures.config())
        #expect(unknown.response.status == 404)
        let session = try await startSession(handler)
        let ok = await handler.handle(body: ConnectorFixtures.body("ping"), sessionId: session, config: ConnectorFixtures.config())
        #expect(ok.response.status == 200)
        #expect(ConnectorFixtures.json(ok.response)?["result"] == .object([:]))
    }

    @Test func notificationsAreAcceptedWithoutABody() async throws {
        let handler = makeHandler()
        let session = try await startSession(handler)
        let result = await handler.handle(
            body: ConnectorFixtures.body("notifications/initialized", id: nil), sessionId: session, config: ConnectorFixtures.config())
        #expect(result.response.status == 202)
        #expect(result.response.body.isEmpty)
    }

    @Test func toolsListShowsOnlyEnabledToolsWithAnnotations() async throws {
        let handler = makeHandler()
        let session = try await startSession(handler)
        let both = await handler.handle(body: ConnectorFixtures.body("tools/list"), sessionId: session, config: ConnectorFixtures.config())
        let tools = try #require(ConnectorFixtures.json(both.response)?["result"]?["tools"]?.arrayValue)
        #expect(Set(tools.compactMap { $0["name"]?.stringValue }) == ConnectorFixtures.bothTools)
        #expect(tools.allSatisfy { $0["annotations"]?["readOnlyHint"]?.boolValue == true })
        let one = await handler.handle(
            body: ConnectorFixtures.body("tools/list"), sessionId: session, config: ConnectorFixtures.config(tools: ["list_today"]))
        #expect(ConnectorFixtures.json(one.response)?["result"]?["tools"]?.arrayValue?.count == 1)
        let none = await handler.handle(
            body: ConnectorFixtures.body("tools/list"), sessionId: session, config: ConnectorFixtures.config(tools: []))
        #expect(ConnectorFixtures.json(none.response)?["result"]?["tools"]?.arrayValue?.isEmpty == true)
    }

    @Test func toolCallReturnsTextAndStructuredContent() async throws {
        let tools = FakeConnectorTools()
        let handler = makeHandler(tools)
        let session = try await startSession(handler)
        let body = ConnectorFixtures.body("tools/call", params: ["name": .string("list_today"), "arguments": .object(["x": .string("ignored")])])
        let result = await handler.handle(body: body, sessionId: session, config: ConnectorFixtures.config())
        let json = try #require(ConnectorFixtures.json(result.response))
        #expect(json["result"]?["structuredContent"]?["tool"]?.stringValue == "list_today")
        let text = try #require(json["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue)
        #expect(text.contains("\"tool\": \"list_today\""))
        #expect(result.call == ConnectorLoggedCall(tool: "list_today", outcome: .allowed))
        #expect(tools.recordedCalls == ["list_today"])
    }

    @Test func unknownAndDisabledToolsAreRefusedWithoutRunning() async throws {
        let tools = FakeConnectorTools()
        let handler = makeHandler(tools)
        let session = try await startSession(handler)
        let unknown = await handler.handle(
            body: ConnectorFixtures.body("tools/call", params: ["name": .string("nope")]), sessionId: session, config: ConnectorFixtures.config())
        #expect(ConnectorFixtures.json(unknown.response)?["error"]?["code"] == .integer(-32602))
        #expect(unknown.call == ConnectorLoggedCall(tool: "-", outcome: .error))
        let disabled = await handler.handle(
            body: ConnectorFixtures.body("tools/call", params: ["name": .string("list_today")]), sessionId: session,
            config: ConnectorFixtures.config(tools: ["get_agent_status"]))
        #expect(ConnectorFixtures.json(disabled.response)?["error"]?["code"] == .integer(-32602))
        #expect(tools.recordedCalls.isEmpty)
    }

    @Test func userRejectionAndFailuresBecomeToolErrors() async throws {
        let tools = FakeConnectorTools()
        let handler = makeHandler(tools)
        let session = try await startSession(handler)
        let body = ConnectorFixtures.body("tools/call", params: ["name": .string("list_today")])
        tools.failure = .rejectedByUser
        let rejected = await handler.handle(body: body, sessionId: session, config: ConnectorFixtures.config())
        #expect(ConnectorFixtures.json(rejected.response)?["result"]?["isError"]?.boolValue == true)
        #expect(rejected.call?.outcome == .rejectedByUser)
        tools.failure = .failed
        let failed = await handler.handle(body: body, sessionId: session, config: ConnectorFixtures.config())
        #expect(failed.call?.outcome == .error)
    }

    @Test func unknownMethodIsMinus32601() async throws {
        let handler = makeHandler()
        let session = try await startSession(handler)
        let result = await handler.handle(body: ConnectorFixtures.body("resources/list"), sessionId: session, config: ConnectorFixtures.config())
        #expect(ConnectorFixtures.json(result.response)?["error"]?["code"] == .integer(-32601))
    }

    @Test func batchesAndGarbageAreRejected() async throws {
        let handler = makeHandler()
        let batch = await handler.handle(
            body: Data("[{\"jsonrpc\":\"2.0\",\"method\":\"ping\",\"id\":1}]".utf8), sessionId: nil, config: ConnectorFixtures.config())
        #expect(ConnectorFixtures.json(batch.response)?["error"]?["code"] == .integer(-32600))
        #expect(batch.response.status == 400)
        let garbage = await handler.handle(body: Data("nope".utf8), sessionId: nil, config: ConnectorFixtures.config())
        #expect(ConnectorFixtures.json(garbage.response)?["error"]?["code"] == .integer(-32700))
        let wrongVersion = await handler.handle(
            body: Data("{\"jsonrpc\":\"1.0\",\"method\":\"ping\",\"id\":1}".utf8), sessionId: nil, config: ConnectorFixtures.config())
        #expect(ConnectorFixtures.json(wrongVersion.response)?["error"]?["code"] == .integer(-32600))
    }
}
