import Foundation
import Synchronization

@testable import BethCore

final class RecordingToolClient: McpToolClient, Sendable {
    private let answer: String
    private let toolCount: Int
    private let storage = Mutex<[McpToolCall]>([])
    private let shutdowns = Mutex(0)

    init(answer: String, toolCount: Int = 3) {
        self.answer = answer
        self.toolCount = toolCount
    }

    private let lateAnswer = Mutex<(tool: String, text: String)?>(nil)

    func answer(_ text: String, after tool: String) {
        lateAnswer.withLock { $0 = (tool, text) }
    }

    var calls: [McpToolCall] { storage.withLock { $0 } }
    var shutdownCount: Int { shutdowns.withLock { $0 } }

    func connect() async throws -> McpServerSummary {
        McpServerSummary(serverName: "fake", serverVersion: "1", toolCount: toolCount, toolNames: [])
    }

    func listTools() async throws -> [McpToolDescriptor] { [] }

    func call(_ call: McpToolCall) async throws -> McpToolResult {
        McpToolResult(text: try await callTool(call))
    }

    func callTool(_ call: McpToolCall) async throws -> String {
        let earlier = storage.withLock { calls in
            defer { calls.append(call) }
            return calls.map(\.name)
        }
        guard let late = lateAnswer.withLock({ $0 }), earlier.contains(late.tool) else { return answer }
        return late.text
    }

    func shutdown() async {
        shutdowns.withLock { $0 += 1 }
    }
}
