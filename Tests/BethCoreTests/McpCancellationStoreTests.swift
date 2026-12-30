import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
@MainActor
struct McpCancellationStoreTests {
    private static let server = """
        while IFS= read -r line; do
          id=$(printf '%s' "$line" | sed -n 's/.*"id":\\([0-9][0-9]*\\).*/\\1/p')
          case "$line" in
            *'"method":"initialize"'*)
              if [ ! -f "$STARTED" ]; then touch "$STARTED"; sleep 2; fi
              printf '{"jsonrpc":"2.0","id":%s,"result":{"serverInfo":{"name":"fake","version":"1"}}}\\n' "$id" ;;
            *'"method":"tools/list"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[{"name":"echo"}]}}\\n' "$id" ;;
            *'"method":"tools/call"'*)
              if [ ! -f "$CALLED" ]; then touch "$CALLED"; sleep 120; fi
              printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"done"}]}}\\n' "$id" ;;
          esac
        done
        """

    private struct Fixture {
        let store: McpServersStore
        let id: UUID
        let directory: String
    }

    private func makeFixture() throws -> Fixture {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let script = directory + "/server.sh"
        try Self.server.write(toFile: script, atomically: true, encoding: .utf8)
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets, tester: tester
        ).loaded()
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = "remote"
        draft.url = "https://mcp.example.com"
        try accounts.save(try #require(draft.build()))
        let launch = McpLaunchSpec(
            command: "/bin/sh", arguments: [script], environment: ["STARTED": directory + "/started", "CALLED": directory + "/called"])
        let search = ExecutableSearchPath(configuration: ExecutableSearchPathConfiguration(environmentPath: "/usr/bin:/bin", shell: nil))
        let dependencies = McpServersDependencies(
            makeClient: { _ in McpClient(launch: launch, searchPath: search) },
            resolveEndpoint: { tester.mcpRequest(for: $0, pending: [:]) })
        return Fixture(store: McpServersStore(accounts: accounts, dependencies: dependencies), id: draft.id, directory: directory)
    }

    private func exists(_ path: String) async -> Bool {
        for _ in 0..<500 {
            if FileManager.default.fileExists(atPath: path) { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    @Test func aCancelledConnectIsNotAFailureAndTheNextConnectAllRetries() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        let connect = Task { await fixture.store.connect(id: fixture.id) }
        #expect(await exists(fixture.directory + "/started"))
        connect.cancel()
        await connect.value
        #expect(fixture.store.state(for: fixture.id) == .idle)
        #expect(fixture.store.supervisor.health(of: .mcpServers) == .running)
        await fixture.store.connectAll()
        guard case .connected = fixture.store.state(for: fixture.id) else {
            Issue.record("expected connected, got \(fixture.store.state(for: fixture.id))")
            return
        }
        await fixture.store.shutdownAll()
    }

    @Test func aCancelledRunStoresNoFailureAndTheServerStaysUsable() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(atPath: fixture.directory) }
        await fixture.store.connect(id: fixture.id)
        let authorization = McpRunAuthorization.confirmedByUser(McpRunRequest(serverId: fixture.id, toolName: "echo", arguments: [:]))
        let run = Task { await fixture.store.run(authorization) }
        #expect(await exists(fixture.directory + "/called"))
        run.cancel()
        #expect(await run.value == .cancelled)
        #expect(fixture.store.lastResults.isEmpty)
        #expect(fixture.store.supervisor.health(of: .mcpServers) == .running)
        #expect(await fixture.store.run(authorization) == .finished(McpToolResult(text: "done")))
        await fixture.store.shutdownAll()
    }
}
