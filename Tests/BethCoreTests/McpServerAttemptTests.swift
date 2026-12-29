import Foundation
import Synchronization
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct McpServerAttemptTests {
    private struct Fixture {
        let store: McpServersStore
        let accounts: CustomAccountsStore
        let clients: Clients
        let id: UUID
        let directory: String
    }

    private final class Clients: Sendable {
        private let storage = Mutex<[FakeMcpToolClient]>([])
        var all: [FakeMcpToolClient] { storage.withLock { $0 } }
        func add(_ client: FakeMcpToolClient) { storage.withLock { $0.append(client) } }
    }

    private func makeFixture(failure: McpTestError? = nil) throws -> Fixture {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets, tester: tester
        ).loaded()
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = "remote"
        draft.url = "https://mcp.example.com"
        try accounts.save(try #require(draft.build()))
        let clients = Clients()
        let dependencies = McpServersDependencies(
            makeClient: { _ in
                let client = FakeMcpToolClient(failure: failure)
                clients.add(client)
                return client
            },
            resolveEndpoint: { tester.mcpRequest(for: $0, pending: [:]) })
        let store = McpServersStore(accounts: accounts, dependencies: dependencies)
        return Fixture(store: store, accounts: accounts, clients: clients, id: draft.id, directory: directory)
    }

    @Test func aRemovedServerKeepsNoAttemptCount() async throws {
        let fixture = try makeFixture(failure: .closed)
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        await fixture.store.connect(id: fixture.id)
        await fixture.store.reconnect(id: fixture.id)
        #expect(fixture.store.connectionAttempts[fixture.id] == 2)
        try fixture.accounts.setEnabled(false, for: fixture.id)
        await fixture.store.sync()
        #expect(fixture.store.connectionAttempts[fixture.id] == nil)
    }

    @Test func anOlderAttemptDoesNotReplaceTheNewerClient() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        await fixture.store.connect(id: fixture.id)
        let first = try #require(fixture.clients.all.first)
        let gate = AsyncStream.makeStream(of: Never.self)
        first.onShutdown { for await _ in gate.stream {} }
        var edited = try #require(fixture.accounts.mcpServers.first)
        if case .mcp(var config) = edited.kind {
            config.transport = .http(url: "https://other.example.com", headers: [])
            edited.kind = .mcp(config)
        }
        try fixture.accounts.save(CustomAccountSubmission(account: edited, secrets: [:]))
        let older = Task { await fixture.store.connect(id: fixture.id) }
        #expect(await waitUntil(timeout: .seconds(30)) { first.shutdownCount == 1 })
        await fixture.store.reconnect(id: fixture.id)
        gate.continuation.finish()
        await older.value
        let live = fixture.clients.all.filter { $0.shutdownCount == 0 }
        #expect(live.count == 1)
        let request = McpRunRequest(serverId: fixture.id, toolName: "echo", arguments: [:])
        _ = await fixture.store.run(.confirmedByUser(request))
        #expect(live.first?.calls.count == 1)
    }
}
