import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
struct McpClientCancellationTests {
    private static let server = """
        while IFS= read -r line; do
          id=$(printf '%s' "$line" | sed -n 's/.*"id":\\([0-9][0-9]*\\).*/\\1/p')
          case "$line" in
            *'"method":"initialize"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"serverInfo":{"name":"fake","version":"1"}}}\\n' "$id" ;;
            *'"method":"tools/list"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[]}}\\n' "$id" ;;
            *'"name":"hang"'*) touch "$MARKER"; sleep 120 ;;
            *'"method":"tools/call"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"done"}]}}\\n' "$id" ;;
          esac
        done
        """

    @Test func cancellingACallEndsItWithoutWaitingForTheDeadline() async throws {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let script = directory + "/server.sh"
        let marker = directory + "/marker"
        try Self.server.write(toFile: script, atomically: true, encoding: .utf8)
        var configuration = McpClientConfiguration()
        configuration.callTimeout = .seconds(20)
        configuration.restartBackoff = [.seconds(30)]
        let search = ExecutableSearchPath(configuration: ExecutableSearchPathConfiguration(environmentPath: "/usr/bin:/bin", shell: nil))
        let client = McpClient(
            launch: McpLaunchSpec(command: "/bin/sh", arguments: [script], environment: ["MARKER": marker]),
            configuration: configuration, searchPath: search)
        let call = Task { try await client.callTool(McpToolCall(name: "hang")) }
        #expect(await eventually { FileManager.default.fileExists(atPath: marker) })
        call.cancel()
        await #expect(throws: CancellationError.self) { try await call.value }
        #expect(try await client.callTool(McpToolCall(name: "echo")) == "done")
        await client.shutdown()
    }
}
