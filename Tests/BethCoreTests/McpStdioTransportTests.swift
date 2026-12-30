import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
struct McpStdioTransportTests {
    private static let fakeServer = """
        while IFS= read -r line; do
          case "$line" in
            *'"method":"initialize"'*) printf '%s\\n' '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-06-18","serverInfo":{"name":"fake","version":"0.1"}}}' ;;
            *'"method":"tools/list"'*) printf '%s\\n' 'not json at all'; printf '%s\\n' '{"jsonrpc":"2.0","method":"notifications/message","params":{}}'; printf '%s\\n' '{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"alpha"},{"name":"beta"}]}}' ;;
          esac
        done
        """

    private func writeScript(_ body: String) throws -> (path: String, directory: String) {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = directory + "/server.sh"
        try body.write(toFile: path, atomically: true, encoding: .utf8)
        return (path, directory)
    }

    private func spec(script: String, environment: [String: String] = [:]) -> McpTestRequest {
        .stdio(McpLaunchSpec(command: "/bin/sh", arguments: [script], environment: environment))
    }

    @Test func closeEndsASendBlockedOnAServerThatNeverReads() async throws {
        let script = try writeScript("exec sleep 600\n")
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let transport = try McpStdioTransport(spec: McpLaunchSpec(command: "/bin/sh", arguments: [script.path], environment: [:]))
        let large = Data(repeating: 0x61, count: 1_048_576)
        let sending = Task { try await transport.send(large, expectingResponseTo: nil) }
        try await Task.sleep(for: .milliseconds(200))
        let started = ContinuousClock.now
        await transport.close()
        #expect(ContinuousClock.now - started < .seconds(120))
        await #expect(throws: (any Error).self) { try await sending.value }
    }

    @Test func handshakeWithFakeServerSucceeds() async throws {
        let script = try writeScript(Self.fakeServer)
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let outcome = await McpConnectionTester().test(spec(script: script.path))
        #expect(outcome == .success(McpServerSummary(serverName: "fake", serverVersion: "0.1", toolCount: 2, toolNames: ["alpha", "beta"])))
    }

    @Test func exitingServerReportsStandardErrorTail() async throws {
        let body = (1...30).map { "echo line\($0) >&2" }.joined(separator: "\n") + "\nexit 3\n"
        let script = try writeScript(body)
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let outcome = await McpConnectionTester().test(spec(script: script.path))
        guard case .failure(let message, let tail) = outcome else {
            Issue.record("expected failure")
            return
        }
        #expect(message == McpTestError.closed.message)
        let lines = try #require(tail).split(separator: "\n")
        #expect(lines.count == 20)
        #expect(lines.last == "line30")
        #expect(lines.first == "line11")
    }

    @Test func aFailedWriteStillCollectsStandardError() async throws {
        let script = try writeScript("exec 0<&-\ntouch \"$0.closed\"\nsleep 0.2\necho late >&2\n")
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let transport = try McpStdioTransport(spec: McpLaunchSpec(command: "/bin/sh", arguments: [script.path], environment: [:]))
        #expect(await waitUntil(timeout: .seconds(30)) { FileManager.default.fileExists(atPath: script.path + ".closed") })
        await #expect(throws: McpTestError.closed) { try await transport.send(Data("{}".utf8), expectingResponseTo: 1) }
        #expect(await transport.standardErrorTail() == "late")
        await transport.close()
    }

    @Test func silentServerTimesOutAndIsKilled() async throws {
        let marker = "beth-timeout-\(UUID().uuidString)"
        let script = try writeScript("trap '' TERM\nwhile true; do sleep 1; done # \(marker)\n")
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let started = Date()
        let outcome = await McpConnectionTester(timeout: .milliseconds(500)).test(spec(script: script.path))
        guard case .failure(let message, _) = outcome else {
            Issue.record("expected failure")
            return
        }
        #expect(message == McpTestError.timedOut(seconds: 1).message)
        #expect(Date().timeIntervalSince(started) < 120)
        let check = try await ProcessCommandRunner().run(CommandRequest(executable: "/usr/bin/pgrep", arguments: ["-f", script.path]))
        #expect(check.standardOutput.isEmpty)
    }

    @Test func oversizedOutputIsRejected() async throws {
        let script = try writeScript("head -c 2000000 /dev/zero | tr '\\0' 'a'\nsleep 5\n")
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let outcome = await McpConnectionTester().test(spec(script: script.path))
        guard case .failure(let message, _) = outcome else {
            Issue.record("expected failure")
            return
        }
        #expect(message == McpTestError.responseTooLarge.message)
    }

    @Test func environmentIsPassedToTheServer() async throws {
        let body = """
            read -r line
            printf '{"jsonrpc":"2.0","id":1,"result":{"serverInfo":{"name":"%s","version":"1"}}}\\n' "$BETH_PROBE"
            read -r line
            read -r line
            printf '%s\\n' '{"jsonrpc":"2.0","id":2,"result":{"tools":[]}}'
            """
        let script = try writeScript(body)
        defer { try? FileManager.default.removeItem(atPath: script.directory) }
        let outcome = await McpConnectionTester().test(spec(script: script.path, environment: ["BETH_PROBE": "probe-value"]))
        guard case .success(let summary) = outcome else {
            Issue.record("expected success")
            return
        }
        #expect(summary.serverName == "probe-value")
    }

    @Test func missingCommandFailsWithoutLaunching() async {
        let outcome = await McpConnectionTester().test(
            .stdio(McpLaunchSpec(command: "beth-no-such-command-\(UUID().uuidString)", arguments: [], environment: [:])))
        guard case .failure(let message, _) = outcome else {
            Issue.record("expected failure")
            return
        }
        #expect(message.contains("was not found"))
    }
}
