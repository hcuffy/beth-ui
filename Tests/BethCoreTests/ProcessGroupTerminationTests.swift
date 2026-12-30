import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
struct ProcessGroupTerminationTests {
    private struct Family {
        let directory = NSTemporaryDirectory() + "beth-group-\(UUID().uuidString)"
        var identifierFile: String { directory + "/child" }
        var script: String { "sleep 60 & echo $! > '\(identifierFile)'; wait" }

        init() throws {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        }

        var grandchild: pid_t? {
            (try? String(contentsOfFile: identifierFile, encoding: .utf8))
                .flatMap { pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }

        func cleanup() {
            if let grandchild { kill(grandchild, SIGKILL) }
            try? FileManager.default.removeItem(atPath: directory)
        }
    }

    private func exits(_ identifier: pid_t) async throws -> Bool {
        for _ in 0..<500 {
            if kill(identifier, 0) != 0 { return true }
            try await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    @Test func aTimeoutStopsGrandchildren() async throws {
        let family = try Family()
        defer { family.cleanup() }
        let request = CommandRequest(executable: "/bin/sh", arguments: ["-c", family.script])
        await #expect(throws: CommandRunnerError.timedOut) { try await ProcessCommandRunner(timeout: 10).run(request) }
        let grandchild = try #require(family.grandchild)
        #expect(try await exits(grandchild))
    }

    @Test func closingAnMcpServerStopsGrandchildren() async throws {
        let family = try Family()
        defer { family.cleanup() }
        let spec = McpLaunchSpec(command: "/bin/sh", arguments: ["-c", family.script], environment: [:])
        let transport = try McpStdioTransport(spec: spec, children: McpChildProcesses())
        #expect(await waitUntil(timeout: .seconds(30)) { family.grandchild != nil })
        let grandchild = try #require(family.grandchild)
        await transport.close()
        #expect(try await exits(grandchild))
    }

    @Test func shutdownStopsGrandchildrenOfAnExitedServer() async throws {
        let family = try Family()
        defer { family.cleanup() }
        let children = McpChildProcesses()
        let script = "sleep 60 & echo $! > '\(family.identifierFile)'"
        let spec = McpLaunchSpec(command: "/bin/sh", arguments: ["-c", script], environment: [:])
        let transport = try McpStdioTransport(spec: spec, children: children)
        #expect(await waitUntil(timeout: .seconds(30)) { family.grandchild != nil })
        let grandchild = try #require(family.grandchild)
        #expect(!children.isEmpty)
        await ServerShutdown(children: children, limit: .milliseconds(100)).run {}
        #expect(try await exits(grandchild))
        await transport.close()
    }
}
