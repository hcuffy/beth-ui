import Foundation
import Synchronization

@testable import BethCore

final class GatedClient: McpToolClient, Sendable {
    private let isLoggedIn: @Sendable () -> Bool
    private let shutdowns = Mutex(0)

    init(isLoggedIn: @escaping @Sendable () -> Bool) {
        self.isLoggedIn = isLoggedIn
    }

    var shutdownCount: Int { shutdowns.withLock { $0 } }

    func connect() async throws -> McpServerSummary {
        guard isLoggedIn() else { throw McpTestError.needsLogin(McpAuthChallenge()) }
        return McpServerSummary(serverName: "fake", serverVersion: "1", toolCount: 1, toolNames: ["echo"])
    }

    func listTools() async throws -> [McpToolDescriptor] { [McpToolDescriptor(name: "echo")] }
    func call(_ call: McpToolCall) async throws -> McpToolResult { McpToolResult(text: "ok") }
    func lastStandardErrorTail() async -> String? { nil }
    func shutdown() async { shutdowns.withLock { $0 += 1 } }
}

final class AnsweringPresenter: McpWebAuthPresenting {
    typealias Answer = @Sendable (URL) async throws -> URL

    private let calls = Mutex(0)
    private let answer: Answer

    init(answer: @escaping Answer) {
        self.answer = answer
    }

    var callCount: Int { calls.withLock { $0 } }

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        calls.withLock { $0 += 1 }
        return try await answer(url)
    }

    static func approve(_ url: URL) -> URL {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let state = items.first { $0.name == "state" }?.value ?? ""
        return McpAuthFixtures.url("beth://oauth/callback?code=code-1&state=\(state)")
    }
}
