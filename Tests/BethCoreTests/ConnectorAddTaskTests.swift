import Foundation
import Testing

@testable import BethCore

@MainActor
final class AddTaskProbe {
    var approvals: [ConnectorApprovalRequest] = []
    var decision = ConnectorApprovalDecision.approved
    let store = LocalTasksStore()

    var writes: ConnectorWriteActions {
        ConnectorWriteActions(
            approve: { [self] request in
                approvals.append(request)
                return decision
            },
            addTask: { [store] draft throws(LocalTaskError) in try store.add(draft) })
    }
}

@MainActor
struct ConnectorAddTaskTests {
    private func makeHandler(_ probe: AddTaskProbe) -> ConnectorMcpHandler {
        let data = ConnectorDataSource(
            liveSessions: { [] }, today: { ConnectorTodayInput(now: Date(), meetings: nil, inboxItems: [], timer: nil) }, writes: probe.writes)
        return ConnectorMcpHandler(tools: ConnectorToolRunner(data: data))
    }

    private func session(_ handler: ConnectorMcpHandler) async throws -> String {
        let result = await handler.handle(
            body: ConnectorFixtures.body("initialize", params: [:]), sessionId: nil,
            config: ConnectorFixtures.config(tools: ConnectorFixtures.allTools))
        return try #require(result.response.headers["Mcp-Session-Id"])
    }

    private func clientSession(_ handler: ConnectorMcpHandler, clientName: JsonValue) async throws -> String {
        let params: [String: JsonValue] = ["clientInfo": .object(["name": clientName, "version": .string("1")])]
        let result = await handler.handle(
            body: ConnectorFixtures.body("initialize", params: params), sessionId: nil,
            config: ConnectorFixtures.config(tools: ConnectorFixtures.allTools))
        return try #require(result.response.headers["Mcp-Session-Id"])
    }

    private func callAddTask(_ handler: ConnectorMcpHandler, session: String) async -> ConnectorMcpResult {
        let params: [String: JsonValue] = ["name": .string("add_task"), "arguments": .object(["title": .string("Buy milk")])]
        return await handler.handle(
            body: ConnectorFixtures.body("tools/call", params: params), sessionId: session,
            config: ConnectorFixtures.config(tools: ConnectorFixtures.allTools))
    }

    @Test func clientNameFromInitializeIsRecordedOnTheTaskOrigin() async throws {
        let probe = AddTaskProbe()
        let handler = makeHandler(probe)
        let session = try await clientSession(handler, clientName: .string("Example\nClient\u{1B}"))
        let result = await callAddTask(handler, session: session)
        #expect(!isError(result))
        let task = try #require(probe.store.tasks.first)
        #expect(task.origin == LocalTaskOrigin(clientName: "Example Client"))
        #expect(task.origin.title == "Remote connector (Example Client)")
        #expect(probe.approvals.first?.summary == "Add task: Buy milk")
    }

    @Test func missingOrInvalidClientNameFallsBackToTheGenericOrigin() async throws {
        for name in [JsonValue.null, .number(5), .string("  "), .object([:])] {
            let probe = AddTaskProbe()
            let handler = makeHandler(probe)
            let session = try await clientSession(handler, clientName: name)
            _ = await callAddTask(handler, session: session)
            #expect(probe.store.tasks.first?.origin == .remoteConnector)
        }
        let probe = AddTaskProbe()
        _ = try await call(makeHandler(probe), arguments: .object(["title": .string("x")]))
        #expect(probe.store.tasks.first?.origin == .remoteConnector)
    }

    @Test func clientNameIsCappedAtTheLimit() async throws {
        let probe = AddTaskProbe()
        let handler = makeHandler(probe)
        let session = try await clientSession(handler, clientName: .string(String(repeating: "n", count: 1000)))
        _ = await callAddTask(handler, session: session)
        #expect(probe.store.tasks.first?.origin.clientName?.count == LocalTaskOrigin.clientNameLimit)
    }

    private func call(_ handler: ConnectorMcpHandler, arguments: JsonValue?) async throws -> ConnectorMcpResult {
        var params: [String: JsonValue] = ["name": .string("add_task")]
        if let arguments { params["arguments"] = arguments }
        return await handler.handle(
            body: ConnectorFixtures.body("tools/call", params: params), sessionId: try await session(handler),
            config: ConnectorFixtures.config(tools: ConnectorFixtures.allTools))
    }

    private func isError(_ result: ConnectorMcpResult) -> Bool {
        ConnectorFixtures.json(result.response)?["result"]?["isError"]?.boolValue == true
    }

    @Test func toolsListHidesAddTaskByDefaultAndShowsItAsAWriteTool() async throws {
        let handler = makeHandler(AddTaskProbe())
        let id = try await session(handler)
        let hidden = await handler.handle(body: ConnectorFixtures.body("tools/list"), sessionId: id, config: ConnectorFixtures.config())
        let hiddenNames = ConnectorFixtures.json(hidden.response)?["result"]?["tools"]?.arrayValue?.compactMap { $0["name"]?.stringValue }
        #expect(hiddenNames?.contains("add_task") == false)
        let shown = await handler.handle(
            body: ConnectorFixtures.body("tools/list"), sessionId: id, config: ConnectorFixtures.config(tools: ConnectorFixtures.allTools))
        let tools = try #require(ConnectorFixtures.json(shown.response)?["result"]?["tools"]?.arrayValue)
        let tool = try #require(tools.first { $0["name"]?.stringValue == "add_task" })
        #expect(tool["annotations"]?["readOnlyHint"]?.boolValue == false)
        #expect(tool["inputSchema"]?["required"] == .array([.string("title")]))
        #expect(tool["inputSchema"]?["additionalProperties"] == .bool(false))
        #expect(ConnectorTools.addTask.isEnabledByDefault == false)
    }

    @Test func badArgumentsAreErrorsAndNeverAskTheGate() async throws {
        let secret = "ghp_" + String(repeating: "a1B2c3D4", count: 5)
        let cases: [JsonValue?] = [
            nil, .string("x"), .object([:]), .object(["note": .string("n")]), .object(["title": .string("a"), "extra": .string("b")]),
            .object(["title": .number(1)]), .object(["title": .string("a"), "note": .number(2)]), .object(["title": .string("   ")]),
            .object(["title": .string(String(repeating: "x", count: 201))]), .object(["title": .string("use \(secret)")]),
            .object(["title": .string("a"), "note": .string("key \(secret)")]),
            .object(["title": .string("a"), "note": .string(String(repeating: "n", count: 2001))]),
            .object(["title": .string(String(repeating: "t", count: 100)), "note": .string(String(repeating: "n", count: 81))]),
        ]
        for arguments in cases {
            let probe = AddTaskProbe()
            let result = try await call(makeHandler(probe), arguments: arguments)
            #expect(isError(result))
            #expect(result.call == ConnectorLoggedCall(tool: "add_task", outcome: .error))
            #expect(probe.approvals.isEmpty)
            #expect(probe.store.tasks.isEmpty)
        }
    }

    @Test func titleAndNoteAtTheLimitFitTheApprovalSummary() async throws {
        let probe = AddTaskProbe()
        let arguments = JsonValue.object(["title": .string(String(repeating: "t", count: 100)), "note": .string(String(repeating: "n", count: 79))])
        let result = try await call(makeHandler(probe), arguments: arguments)
        #expect(!isError(result))
        let summary = try #require(probe.approvals.first?.summary)
        #expect(ConnectorApprovalGate.safeSummary(summary) == summary)
    }

    @Test func schemaLimitsMatchTheApprovalSummary() {
        let properties = ConnectorTools.addTask.inputSchema["properties"]
        #expect(properties?["title"]?["maxLength"] == .number(100))
        #expect(properties?["note"]?["maxLength"] == .number(150))
    }

    @Test func rejectedCallStoresNothing() async throws {
        let probe = AddTaskProbe()
        probe.decision = .rejected
        let result = try await call(makeHandler(probe), arguments: .object(["title": .string("Buy milk")]))
        let text = ConnectorFixtures.json(result.response)?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue
        #expect(text == "The user rejected this action.")
        #expect(isError(result))
        #expect(result.call?.outcome == .rejectedByUser)
        #expect(probe.approvals.count == 1)
        #expect(probe.store.tasks.isEmpty)
    }

    @Test func timedOutAndNotShownApprovalsSayWhyAndStoreNothing() async throws {
        let cases: [(ConnectorApprovalDecision, ConnectorCallOutcome, String)] = [
            (.timedOut, .timedOut, "did not answer"), (.notShown, .notShown, "could not show"),
        ]
        for (decision, outcome, phrase) in cases {
            let probe = AddTaskProbe()
            probe.decision = decision
            let result = try await call(makeHandler(probe), arguments: .object(["title": .string("Buy milk")]))
            let text = ConnectorFixtures.json(result.response)?["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue ?? ""
            #expect(text.contains(phrase))
            #expect(isError(result))
            #expect(result.call?.outcome == outcome)
            #expect(probe.store.tasks.isEmpty)
        }
    }

    @Test func approvedCallStoresTheTaskAndReturnsItsId() async throws {
        let probe = AddTaskProbe()
        let result = try await call(makeHandler(probe), arguments: .object(["title": .string(" Buy\nmilk "), "note": .string("two\nlines")]))
        #expect(!isError(result))
        #expect(result.call == ConnectorLoggedCall(tool: "add_task", outcome: .allowed))
        let task = try #require(probe.store.tasks.first)
        #expect(task.title == "Buy milk")
        #expect(task.note == "two\nlines")
        #expect(task.origin == .remoteConnector)
        let structured = ConnectorFixtures.json(result.response)?["result"]?["structuredContent"]
        #expect(structured == .object(["added": .bool(true), "id": .string(task.id), "title": .string("Buy milk")]))
        #expect(probe.approvals.first?.summary == "Add task: Buy milk — Note: two\nlines")
        #expect(probe.approvals.first?.tool.name == "add_task")
    }

    @Test func aFullStoreFailsTheCallAfterApproval() async throws {
        let probe = AddTaskProbe()
        for index in 0..<LocalTaskValidator.maximumTasks { try probe.store.add(LocalTaskDraft(title: "t\(index)", origin: .remoteConnector)) }
        let result = try await call(makeHandler(probe), arguments: .object(["title": .string("one more")]))
        #expect(isError(result))
        #expect(result.call?.outcome == .error)
        #expect(probe.store.tasks.count == LocalTaskValidator.maximumTasks)
    }
}
