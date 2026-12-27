import Foundation
import Synchronization
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct McpServersStoreTests {
    private final class Box<Value: Sendable>: Sendable {
        private let storage: Mutex<Value>

        init(_ value: Value) {
            storage = Mutex(value)
        }

        func withLock<Result: Sendable>(_ body: (inout sending Value) -> sending Result) -> sending Result {
            storage.withLock(body)
        }
    }

    private struct Fixture {
        let store: McpServersStore
        let accounts: CustomAccountsStore
        let clients: Box<[FakeMcpToolClient]>
        let endpoints: Box<[McpEndpoint]>
        let directory: String
    }

    private func makeFixture(client: @escaping @Sendable () -> FakeMcpToolClient = { FakeMcpToolClient() }) -> Fixture {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets, tester: tester
        ).loaded()
        let clients = Box<[FakeMcpToolClient]>([])
        let endpoints = Box<[McpEndpoint]>([])
        let dependencies = McpServersDependencies(
            makeClient: { endpoint in
                let created = client()
                clients.withLock { $0.append(created) }
                endpoints.withLock { $0.append(endpoint) }
                return created
            },
            resolveEndpoint: { tester.mcpRequest(for: $0, pending: [:]) })
        return Fixture(
            store: McpServersStore(accounts: accounts, dependencies: dependencies), accounts: accounts, clients: clients, endpoints: endpoints,
            directory: directory)
    }

    private func addStdio(_ fixture: Fixture, name: String = "local", argument: String = "/path/server.js") throws -> UUID {
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = name
        draft.command = "node"
        draft.argumentEntries = [CustomDraftEntry(value: argument)]
        try fixture.accounts.save(try #require(draft.build()))
        return draft.id
    }

    private func addHttp(_ fixture: Fixture) throws -> UUID {
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = "remote"
        draft.url = "https://mcp.example.com"
        try fixture.accounts.save(try #require(draft.build()))
        return draft.id
    }

    @Test func stdioServerWaitsForConfirmationBeforeAnyClientExists() async throws {
        let fixture = makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addStdio(fixture)
        await fixture.store.connectAll()
        #expect(fixture.store.state(for: id) == .needsConfirmation(commandLine: "node /path/server.js"))
        #expect(fixture.clients.withLock { $0.isEmpty })
        await fixture.store.confirmAndConnect(id: id)
        guard case .connected(let summary, let tools) = fixture.store.state(for: id) else {
            Issue.record("expected connected")
            return
        }
        #expect(summary.serverName == "fake")
        #expect(tools.map(\.name) == ["echo"])
        await fixture.store.connectAll()
        #expect(fixture.clients.withLock { $0.count } == 1)
    }

    @Test func httpServerConnectsWithoutConfirmation() async throws {
        let fixture = makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addHttp(fixture)
        await fixture.store.connectAll()
        guard case .connected = fixture.store.state(for: id) else {
            Issue.record("expected connected")
            return
        }
        guard case .http = fixture.endpoints.withLock({ $0.first }) else {
            Issue.record("expected http endpoint")
            return
        }
    }

    @Test func failureKeepsMessageAndStandardErrorTail() async throws {
        let fixture = makeFixture { FakeMcpToolClient(failure: .closed) }
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addHttp(fixture)
        await fixture.store.connect(id: id)
        #expect(fixture.store.state(for: id) == .failed(message: McpTestError.closed.message, standardErrorTail: "stderr line"))
        #expect(fixture.store.failedCount == 1)
    }

    @Test func runsAreSingleFlightPerServerAndResultsStayInMemory() async throws {
        let fixture = makeFixture { FakeMcpToolClient(callDelay: .milliseconds(300)) }
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addHttp(fixture)
        await fixture.store.connect(id: id)
        let request = McpRunRequest(serverId: id, toolName: "echo", arguments: ["a": .string("b")])
        let first = Task { await fixture.store.run(.confirmedByUser(request)) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(fixture.store.runningServerIds == [id])
        #expect(await fixture.store.run(.confirmedByUser(request)) == .busy)
        #expect(await first.value == .finished(McpToolResult(text: "ok")))
        #expect(fixture.store.runningServerIds.isEmpty)
        #expect(fixture.store.lastResults[McpServersStore.resultKey(serverId: id, toolName: "echo")] == .finished(McpToolResult(text: "ok")))
        #expect(fixture.clients.withLock { $0[0].calls.count } == 1)
    }

    @Test func onlyAUserConfirmedRunReachesAToolThatIsNotReadOnly() async throws {
        let fixture = makeFixture { FakeMcpToolClient(tools: [McpToolDescriptor(name: "delete_issue")]) }
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addHttp(fixture)
        await fixture.store.connect(id: id)
        let request = McpRunRequest(serverId: id, toolName: "delete_issue", arguments: [:])
        #expect(await fixture.store.run(.readOnlyRun(request)) == .failed("This tool needs your confirmation before it runs."))
        #expect(fixture.clients.withLock { $0[0].calls.isEmpty })
        #expect(await fixture.store.run(.confirmedByUser(request)) == .finished(McpToolResult(text: "ok")))
        #expect(fixture.clients.withLock { $0[0].calls.count } == 1)
    }

    @Test func aScheduledRunCannotBeAuthorizedWithoutAMatchingApproval() {
        var widget = McpWidget(serverId: UUID(), toolName: "echo", arguments: [:], title: "Example")
        #expect(McpRunAuthorization.approvedSchedule(of: widget) == nil)
        widget.scheduledRunApproval = widget.currentRunApproval
        #expect(McpRunAuthorization.approvedSchedule(of: widget) == .readOnlyRun(McpRunRequest(widget: widget)))
        widget.toolName = "other"
        #expect(McpRunAuthorization.approvedSchedule(of: widget) == nil)
    }

    @Test func runWithoutConnectionFails() async throws {
        let fixture = makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addHttp(fixture)
        let outcome = await fixture.store.run(.confirmedByUser(McpRunRequest(serverId: id, toolName: "echo", arguments: [:])))
        #expect(outcome == .failed("The server is not connected."))
    }

    @Test func clientIsRebuiltWhenTheConfigurationChanges() async throws {
        let fixture = makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addStdio(fixture)
        await fixture.store.confirmAndConnect(id: id)
        #expect(fixture.clients.withLock { $0.count } == 1)
        var edited = try #require(fixture.accounts.mcpServers.first)
        if case .mcp(var config) = edited.kind {
            config.transport = .stdio(command: "node", arguments: [.plain("/other.js")], environment: [])
            edited.kind = .mcp(config)
        }
        try fixture.accounts.save(CustomAccountSubmission(account: edited, secrets: [:]))
        await fixture.store.sync()
        #expect(fixture.store.state(for: id) == .idle)
        #expect(fixture.clients.withLock { $0[0].shutdownCount } == 1)
        await fixture.store.confirmAndConnect(id: id)
        #expect(fixture.clients.withLock { $0.count } == 2)
    }

    @Test func disabledServerIsShutDownAndRemoved() async throws {
        let fixture = makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addHttp(fixture)
        await fixture.store.connect(id: id)
        try fixture.accounts.setEnabled(false, for: id)
        await fixture.store.sync()
        #expect(fixture.clients.withLock { $0[0].shutdownCount } == 1)
        #expect(fixture.store.states[id] == nil)
        #expect(fixture.store.enabledServers.isEmpty)
    }

    @Test func shutdownAllStopsEveryClient() async throws {
        let fixture = makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addHttp(fixture)
        await fixture.store.connect(id: id)
        await fixture.store.shutdownAll()
        #expect(fixture.clients.withLock { $0[0].shutdownCount } == 1)
        #expect(fixture.store.state(for: id) == .idle)
    }

    @Test func selectionAndSearchUseServerAndToolIds() async throws {
        let tools = [
            McpToolDescriptor(name: "get_issue", title: "Fetch", description: "Reads one"),
            McpToolDescriptor(name: "delete_issue", description: "Removes it"),
        ]
        let fixture = makeFixture { FakeMcpToolClient(tools: tools) }
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let id = try addHttp(fixture)
        await fixture.store.connect(id: id)
        let toolId = McpServersStore.resultKey(serverId: id, toolName: "delete_issue")
        #expect(fixture.store.selection(forToolId: toolId)?.tool.name == "delete_issue")
        #expect(fixture.store.selection(forToolId: "nonsense") == nil)
        #expect(fixture.store.selection(forToolId: nil) == nil)
        #expect(fixture.store.filteredTools(for: id, matching: "FETCH").map(\.name) == ["get_issue"])
        #expect(fixture.store.filteredTools(for: id, matching: "removes").map(\.name) == ["delete_issue"])
        #expect(fixture.store.filteredTools(for: id, matching: "  ").count == 2)
        #expect(fixture.store.visibleToolIds(matching: "issue").count == 2)
    }

    @Test func resultDisplayCombinesTextAndStructuredAndCaps() {
        let both = McpResultDisplay(result: McpToolResult(text: "hi\u{1B}", structured: .object(["a": .number(1)])))
        #expect(both.text == "hi\n\n{\n  \"a\": 1\n}")
        #expect(!both.isTruncated)
        let long = McpResultDisplay(result: McpToolResult(text: String(repeating: "a", count: 200_050)))
        #expect(long.isTruncated)
        #expect(long.text.count == 200_000)
    }
}
