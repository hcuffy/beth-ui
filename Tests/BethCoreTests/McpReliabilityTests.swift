import Foundation
import Synchronization
import Testing

@testable import BethCore

struct McpLineLimitTests {
    @Test func onlyASingleOversizedLineIsRejected() throws {
        var buffer = McpLineBuffer(limit: 10)
        for _ in 0..<5 { #expect(try buffer.append(Data("123456\n".utf8)).count == 1) }
        #expect(throws: McpTestError.responseTooLarge) { try buffer.append(Data("12345678901\n".utf8)) }
    }

    @Test func aServerSentEventCountsItsDataAndResetsAfterDispatch() {
        var parser = ServerSentEventParser()
        _ = parser.feed(line: "data: 1234")
        _ = parser.feed(line: "data: 1234")
        #expect(parser.dataByteCount == 10)
        _ = parser.feed(line: "")
        #expect(parser.dataByteCount == 0)
    }
}

@Suite(.usesPipes, .serialized)
@MainActor
struct McpReliabilityTests {
    private static let server = """
        echo started >> "$0.starts"
        payload=$(head -c 200000 /dev/zero | tr '\\0' a)
        while IFS= read -r line; do
          id=$(printf '%s' "$line" | sed -n 's/.*"id":\\([0-9]*\\).*/\\1/p')
          case "$line" in
            *'"method":"initialize"'*) sleep 0.5; printf '{"jsonrpc":"2.0","id":%s,"result":{"serverInfo":{"name":"fake"}}}\\n' "$id" ;;
            *'"method":"tools/list"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[{"name":"echo"}]}}\\n' "$id" ;;
            *'"method":"tools/call"'*)
              printf '%s\\n' '{"jsonrpc":"2.0","id":"keepalive","method":"ping"}'
              IFS= read -r pong
              case "$pong" in
                *'"id":"keepalive"'*'"result":{}'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"%s"}]}}\\n' "$id" "$payload" ;;
              esac ;;
          esac
        done
        """

    private func makeScript() throws -> (launch: McpLaunchSpec, directory: String) {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = directory + "/server.sh"
        try Self.server.write(toFile: path, atomically: true, encoding: .utf8)
        return (McpLaunchSpec(command: "/bin/sh", arguments: [path], environment: [:]), directory)
    }

    @Test func aLongSessionPastOneMebibyteStaysConnectedAndAnswersPings() async throws {
        let script = try makeScript()
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let client = McpClient(launch: script.launch)
        _ = try await client.connect()
        for _ in 0..<8 { #expect(try await client.callTool(McpToolCall(name: "echo")).count == 200_000) }
        let starts = try String(contentsOfFile: script.directory + "/server.sh.starts", encoding: .utf8)
        #expect(starts.split(separator: "\n").count == 1)
        await client.shutdown()
    }

    @Test func reconnectingDuringAConnectLeavesOneLiveSession() async throws {
        let script = try makeScript()
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: script.directory)), secretStore: secrets, tester: tester
        ).loaded()
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = "remote"
        draft.url = "https://mcp.example.com"
        try accounts.save(try #require(draft.build()))
        let clients = Mutex<[McpClient]>([])
        let store = McpServersStore(
            accounts: accounts,
            dependencies: McpServersDependencies(
                makeClient: { _ in
                    let client = McpClient(launch: script.launch)
                    clients.withLock { $0.append(client) }
                    return client
                },
                resolveEndpoint: { tester.mcpRequest(for: $0, pending: [:]) }))
        let first = Task { await store.connect(id: draft.id) }
        _ = await waitUntil(timeout: .seconds(30)) { clients.withLock { $0.count } == 1 }
        let second = Task { await store.reconnect(id: draft.id) }
        _ = await waitUntil(timeout: .seconds(30)) { clients.withLock { $0.count } == 2 }
        #expect(store.connectionAttempts[draft.id] == 2)
        await first.value
        await second.value
        guard case .connected = store.state(for: draft.id) else {
            Issue.record("expected connected, got \(store.state(for: draft.id))")
            return
        }
        #expect(store.connectionAttempts[draft.id] == nil)
        var live = 0
        for client in clients.withLock({ $0 }) where await client.hasActiveSession { live += 1 }
        #expect(live == 1)
        await store.shutdownAll()
    }
}
