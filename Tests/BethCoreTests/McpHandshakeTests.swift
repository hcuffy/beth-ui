import Foundation
import Testing

@testable import BethCore

actor ScriptedTransport: McpTransport {
    private(set) var sent: [Data] = []
    private let responses: [Int: String]

    init(responses: [Int: String]) {
        self.responses = responses
    }

    func send(_ message: Data, expectingResponseTo id: Int?) async throws -> Data? {
        sent.append(message)
        guard let id else { return nil }
        return responses[id].map { Data($0.utf8) }
    }

    func standardErrorTail() -> String? { nil }

    func close() async {}
}

struct McpHandshakeTests {
    @Test func collectsServerInfoAndToolNames() async throws {
        let transport = ScriptedTransport(responses: [
            1: #"{"jsonrpc":"2.0","id":1,"result":{"serverInfo":{"name":"demo","version":"2.0"}}}"#,
            2:
                #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"a"},{"name":"b"},{"name":"c"},{"name":"d"},{"name":"e"},{"name":"f"},{"name":"g"}]}}"#,
        ])
        let summary = try await McpHandshake(clientVersion: "1.0").run(over: transport)
        #expect(summary == McpServerSummary(serverName: "demo", serverVersion: "2.0", toolCount: 7, toolNames: ["a", "b", "c", "d", "e"]))
        let sent = await transport.sent.map { String(decoding: $0, as: UTF8.self) }
        #expect(sent.count == 3)
        #expect(sent[0].contains("\"method\":\"initialize\""))
        #expect(sent[1].contains("notifications/initialized"))
        #expect(!sent[1].contains("\"id\""))
        #expect(sent[2].contains("\"method\":\"tools/list\""))
    }

    @Test func initializeErrorStopsTheHandshake() async {
        let transport = ScriptedTransport(responses: [
            1: #"{"jsonrpc":"2.0","id":1,"error":{"code":-32000,"message":"nope"}}"#
        ])
        await #expect(throws: McpTestError.rpc(code: -32000, message: "nope")) {
            try await McpHandshake(clientVersion: "1.0").run(over: transport)
        }
        #expect(await transport.sent.count == 1)
    }

    @Test func missingServerInfoFallsBackToUnknown() async throws {
        let transport = ScriptedTransport(responses: [
            1: #"{"jsonrpc":"2.0","id":1,"result":{}}"#,
            2: #"{"jsonrpc":"2.0","id":2,"result":{"tools":[]}}"#,
        ])
        let summary = try await McpHandshake(clientVersion: "1.0").run(over: transport)
        #expect(summary.serverName == "unknown")
        #expect(summary.toolCount == 0)
    }
}
