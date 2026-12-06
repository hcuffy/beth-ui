import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
struct McpClientTests {
    static let server = """
        while IFS= read -r line; do
          id=$(printf '%s' "$line" | sed -n 's/.*"id":\\([0-9][0-9]*\\).*/\\1/p')
          case "$line" in
            *'"method":"initialize"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"serverInfo":{"name":"fake","version":"1"}}}\\n' "$id" ;;
            *'"method":"tools/list"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[{"name":"echo"},{"name":"hang"}]}}\\n' "$id" ;;
            *'"method":"tools/call"'*)
              case "$line" in
                *'"name":"crashOnce"'*) if [ ! -f "$MARKER" ]; then touch "$MARKER"; exit 1; fi ;;
                *'"name":"hang"'*) sleep 30 ;;
                *'"name":"fail"'*) printf '{"jsonrpc":"2.0","id":%s,"result":{"isError":true,"content":[{"type":"text","text":"broken"}]}}\\n' "$id"; continue ;;
                *'"name":"big"'*) head -c 2000000 /dev/zero | tr '\\0' 'a'; printf '\\n'; continue ;;
              esac
              printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"pid:%s"},{"type":"image","data":"x"},{"type":"text","text":"done"}]}}\\n' "$id" "$$" ;;
          esac
        done
        """

    private func makeDirectory() throws -> String {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeClient(directory: String, configuration: McpClientConfiguration = McpClientConfiguration()) throws -> McpClient {
        let script = directory + "/server.sh"
        try Self.server.write(toFile: script, atomically: true, encoding: .utf8)
        let launch = McpLaunchSpec(command: "/bin/sh", arguments: [script], environment: ["MARKER": directory + "/marker"])
        let search = ExecutableSearchPath(configuration: ExecutableSearchPathConfiguration(environmentPath: "/usr/bin:/bin", shell: nil))
        return McpClient(launch: launch, configuration: configuration, searchPath: search)
    }

    private func fastConfiguration() -> McpClientConfiguration {
        var configuration = McpClientConfiguration()
        configuration.restartBackoff = [.milliseconds(10)]
        return configuration
    }

    private func processId(in text: String) -> String? {
        text.split(separator: "\n").first { $0.hasPrefix("pid:") }.map(String.init)
    }

    @Test func connectListsToolsAndCallReturnsTextContent() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let client = try makeClient(directory: directory, configuration: fastConfiguration())
        let summary = try await client.connect()
        #expect(summary.serverName == "fake")
        #expect(summary.toolCount == 2)
        let first = try await client.callTool(McpToolCall(name: "echo"))
        let second = try await client.callTool(McpToolCall(name: "echo", arguments: ["key": "value"]))
        #expect(first.hasSuffix("\ndone"))
        #expect(processId(in: first) == processId(in: second))
        #expect(await client.hasActiveSession)
        await client.shutdown()
        #expect(await !client.hasActiveSession)
    }

    @Test func toolErrorIsReportedAndKeepsTheSession() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let client = try makeClient(directory: directory, configuration: fastConfiguration())
        await #expect(throws: McpTestError.toolFailed("broken")) { try await client.callTool(McpToolCall(name: "fail")) }
        #expect(await client.hasActiveSession)
        await client.shutdown()
    }

    @Test func slowCallTimesOutAndNextCallRestartsTheServer() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var configuration = fastConfiguration()
        configuration.callTimeout = .seconds(1)
        configuration.connectTimeout = .seconds(30)
        let client = try makeClient(directory: directory, configuration: configuration)
        let before = try await client.callTool(McpToolCall(name: "echo"))
        await #expect(throws: McpTestError.timedOut(seconds: 1)) { try await client.callTool(McpToolCall(name: "hang")) }
        #expect(await !client.hasActiveSession)
        let after = try await client.callTool(McpToolCall(name: "echo"))
        #expect(processId(in: before) != processId(in: after))
        await client.shutdown()
    }

    @Test func crashDuringAnUnsafeCallIsNotRetried() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let client = try makeClient(directory: directory, configuration: fastConfiguration())
        _ = try await client.callTool(McpToolCall(name: "echo"))
        await #expect(throws: McpTestError.transport(McpClient.unknownResultMessage)) { try await client.callTool(McpToolCall(name: "crashOnce")) }
        await client.shutdown()
    }

    @Test func crashDuringACallRestartsAndRetriesOnce() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let client = try makeClient(directory: directory, configuration: fastConfiguration())
        let before = try await client.callTool(McpToolCall(name: "echo"))
        let retried = try await client.callTool(McpToolCall(name: "crashOnce", isSafeToRetry: true))
        #expect(retried.hasSuffix("\ndone"))
        #expect(processId(in: before) != processId(in: retried))
        await client.shutdown()
    }

    @Test func idleSessionIsShutDownAndStartedAgain() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        var configuration = fastConfiguration()
        configuration.idleTimeout = .milliseconds(200)
        let client = try makeClient(directory: directory, configuration: configuration)
        let before = try await client.callTool(McpToolCall(name: "echo"))
        try await Task.sleep(for: .seconds(1.5))
        #expect(await !client.hasActiveSession)
        let after = try await client.callTool(McpToolCall(name: "echo"))
        #expect(processId(in: before) != processId(in: after))
        await client.shutdown()
    }

    @Test func oversizedResponseIsRejected() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let client = try makeClient(directory: directory, configuration: fastConfiguration())
        await #expect(throws: McpTestError.responseTooLarge) { try await client.callTool(McpToolCall(name: "big")) }
        #expect(await !client.hasActiveSession)
        await client.shutdown()
    }

    @Test func missingCommandFailsToConnect() async {
        let search = ExecutableSearchPath(configuration: ExecutableSearchPathConfiguration(environmentPath: "/usr/bin", shell: nil))
        let launch = McpLaunchSpec(command: "beth-no-such-command", arguments: [], environment: [:])
        let client = McpClient(launch: launch, searchPath: search)
        await #expect(throws: McpTestError.self) { try await client.connect() }
    }
}
