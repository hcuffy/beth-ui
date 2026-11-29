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
        storage.withLock { $0.append(call) }
        return answer
    }

    func shutdown() async {
        shutdowns.withLock { $0 += 1 }
    }
}
