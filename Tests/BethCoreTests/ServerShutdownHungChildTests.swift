import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
struct ServerShutdownHungChildTests {
    private func transport(_ script: String, children: McpChildProcesses) throws -> McpStdioTransport {
        try McpStdioTransport(spec: McpLaunchSpec(command: "/bin/sh", arguments: ["-c", script], environment: [:]), children: children)
    }

    @Test func shutdownReturnsAndKillsAChildThatIgnoresTermination() async throws {
        let children = McpChildProcesses()
        let hung = try transport("trap '' TERM; exec sleep 30", children: children)
        try await Task.sleep(for: .milliseconds(200))
        let started = ContinuousClock.now
        await ServerShutdown(children: children, limit: .milliseconds(200)).run { try? await Task.sleep(for: .seconds(30)) }
        #expect(ContinuousClock.now - started < .seconds(3))
        #expect(await waitUntil { children.isEmpty })
        await hung.close()
    }

    @Test(arguments: ["trap '' TERM; exec sleep 30", "trap '' TERM; sleep 8; true"])
    func closeReturnsWhenAWriteIsBlocked(script: String) async throws {
        let blocked = try transport(script, children: McpChildProcesses())
        let sending = Task { try await blocked.send(Data(repeating: 0x61, count: 1_048_576), expectingResponseTo: nil) }
        try await Task.sleep(for: .milliseconds(200))
        let started = ContinuousClock.now
        await blocked.close()
        #expect(ContinuousClock.now - started < .seconds(6))
        await #expect(throws: (any Error).self) { try await sending.value }
    }
}
