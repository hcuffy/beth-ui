import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct McpClientToolsTests {
    static let server = """
        while IFS= read -r line; do
          id=$(printf '%s' "$line" | sed -n 's/.*"id":\\([0-9][0-9]*\\).*/\\1/p')
          case "$line" in
            *'"method":"initialize"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"serverInfo":{"name":"fake","version":"1"}}}\\n' "$id" ;;
            *'"method":"tools/list"'*'"cursor":"p2"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[{"name":"second"}]}}\\n' "$id" ;;
            *'"method":"tools/list"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[{"name":"first","description":"d","inputSchema":{"type":"object","properties":{"a":{"type":"string"}}},"annotations":{"readOnlyHint":true}}],"nextCursor":"p2"}}\\n' "$id" ;;
            *'"method":"tools/call"'*)
              case "$line" in
                *'"name":"slow"'*) sleep 30 ;;
                *'"name":"fail"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"isError":true,"content":[{"type":"text","text":"broken"}]}}\\n' "$id" ;;
                *'"count":2'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"two"},{"type":"image","data":"x"}],"structuredContent":{"ok":true}}}\\n' "$id" ;;
                *) printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"plain"}]}}\\n' "$id" ;;
              esac ;;
          esac
        done
        """

    private func makeClient(directory: String, callTimeout: Duration = .seconds(15)) throws -> McpClient {
        let script = directory + "/server.sh"
        try Self.server.write(toFile: script, atomically: true, encoding: .utf8)
        let launch = McpLaunchSpec(command: "/bin/sh", arguments: [script], environment: [:])
        let search = ExecutableSearchPath(configuration: ExecutableSearchPathConfiguration(environmentPath: "/usr/bin:/bin", shell: nil))
        var configuration = McpClientConfiguration()
        configuration.callTimeout = callTimeout
        return McpClient(endpoint: .stdio(launch), configuration: configuration, searchPath: search)
    }

    private func makeDirectory() throws -> String {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test func listToolsFollowsPagesAndKeepsTheSession() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let client = try makeClient(directory: directory)
        let summary = try await client.connect()
        #expect(summary.toolCount == 2)
        let tools = try await client.listTools()
        #expect(tools.map(\.name) == ["first", "second"])
        #expect(tools[0].annotations?.readOnlyHint == true)
        let again = try await client.listTools()
        #expect(again.map(\.name) == ["first", "second"])
        await client.shutdown()
    }

    @Test func callReturnsStructuredResultAndErrorsAsData() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let client = try makeClient(directory: directory)
        let structured = try await client.call(McpToolCall(name: "t", arguments: ["count": .number(2)]))
        #expect(structured.text == "two\n[image omitted]")
        #expect(structured.structured == .object(["ok": .bool(true)]))
        #expect(!structured.isError)
        let failed = try await client.call(McpToolCall(name: "fail"))
        #expect(failed.isError)
        #expect(failed.text == "broken")
        await #expect(throws: McpTestError.toolFailed("broken")) { try await client.callTool(McpToolCall(name: "fail")) }
        #expect(try await client.callTool(McpToolCall(name: "t")) == "plain")
        await client.shutdown()
    }

    @Test func timeoutNamesTheConfiguredSeconds() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let client = try makeClient(directory: directory, callTimeout: .seconds(3))
        await #expect(throws: McpTestError.timedOut(seconds: 3)) { try await client.call(McpToolCall(name: "slow")) }
        await client.shutdown()
    }
}
