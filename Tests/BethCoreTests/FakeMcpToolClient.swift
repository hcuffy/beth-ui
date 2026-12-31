import Foundation
import Synchronization

@testable import BethCore

final class FakeMcpToolClient: McpToolClient, Sendable {
    private struct State {
        var connects = 0
        var shutdowns = 0
        var calls: [McpToolCall] = []
        var resultText = "ok"
        var onConnect: (@Sendable () async -> Void)?
        var onCall: (@Sendable () async -> Void)?
        var onShutdown: (@Sendable () async -> Void)?
    }

    private let state = Mutex(State())
    private let tools: [McpToolDescriptor]
    private let failure: McpTestError?
    private let callDelay: Duration

    init(tools: [McpToolDescriptor] = [McpToolDescriptor(name: "echo")], failure: McpTestError? = nil, callDelay: Duration = .zero) {
        self.tools = tools
        self.failure = failure
        self.callDelay = callDelay
    }

    var connectCount: Int { state.withLock { $0.connects } }
    var shutdownCount: Int { state.withLock { $0.shutdowns } }
    var calls: [McpToolCall] { state.withLock { $0.calls } }

    func setResult(_ text: String) { state.withLock { $0.resultText = text } }

    func onConnect(_ hook: @escaping @Sendable () async -> Void) { state.withLock { $0.onConnect = hook } }

    func onCall(_ hook: @escaping @Sendable () async -> Void) { state.withLock { $0.onCall = hook } }

    func onShutdown(_ hook: @escaping @Sendable () async -> Void) { state.withLock { $0.onShutdown = hook } }

    func connect() async throws -> McpServerSummary {
        if let hook = state.withLock({ $0.onConnect }) { await hook() }
        state.withLock { $0.connects += 1 }
        try Task.checkCancellation()
        if let failure { throw failure }
        return McpServerSummary(serverName: "fake", serverVersion: "1", toolCount: tools.count, toolNames: tools.map(\.name))
    }

    func listTools() async throws -> [McpToolDescriptor] { tools }

    func call(_ call: McpToolCall) async throws -> McpToolResult {
        state.withLock { $0.calls.append(call) }
        if let hook = state.withLock({ $0.onCall }) { await hook() }
        try await Task.sleep(for: callDelay)
        return McpToolResult(text: state.withLock { $0.resultText })
    }

    func lastStandardErrorTail() async -> String? { failure == nil ? nil : "stderr line" }

    func shutdown() async {
        state.withLock { $0.shutdowns += 1 }
        if let hook = state.withLock({ $0.onShutdown }) { await hook() }
    }
}
