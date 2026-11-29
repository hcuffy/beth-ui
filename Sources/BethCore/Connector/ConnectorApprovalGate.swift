import Foundation

public struct ConnectorApprovalPrompt: Equatable, Sendable {
    public var id: String
    public var title: String
    public var summary: String
}

public enum ConnectorApprovalDecision: Equatable, Sendable {
    case approved
    case rejected
    case timedOut
    case notShown
}

@MainActor
public protocol ConnectorApprovalNotifying: AnyObject {
    func post(_ prompt: ConnectorApprovalPrompt) async -> Bool
    func withdraw(id: String)
}

@MainActor
public final class ConnectorApprovalGate {
    public nonisolated static let summaryLimit = 200
    public nonisolated static let hiddenValue = "[hidden]"

    private var pending: [String: CheckedContinuation<ConnectorApprovalDecision, Never>] = [:]
    private let notifier: any ConnectorApprovalNotifying
    private let timeout: Duration
    private let sleep: @Sendable (Duration) async -> Void

    public init(
        notifier: any ConnectorApprovalNotifying, timeout: Duration = .seconds(ConnectorLimits.approvalTimeoutSeconds),
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.notifier = notifier
        self.timeout = timeout
        self.sleep = sleep
    }

    public nonisolated static func safeSummary(_ text: String) -> String {
        let words = ControlCharacterSanitizer.singleLine(text).split(separator: " ", omittingEmptySubsequences: true)
        let cleaned = words.map { word in SecretDetector.containsSecretLikeValue(String(word)) ? hiddenValue : String(word) }
        return String(cleaned.joined(separator: " ").prefix(summaryLimit))
    }

    public func requestApproval(tool: ConnectorTool, summary: String) async -> ConnectorApprovalDecision {
        let prompt = ConnectorApprovalPrompt(id: UUID().uuidString, title: tool.title, summary: Self.safeSummary(summary))
        let timeoutTask = Task { [sleep, timeout, weak self] in
            await sleep(timeout)
            guard !Task.isCancelled else { return }
            self?.finish(id: prompt.id, decision: .timedOut)
        }
        let decision = await withCheckedContinuation { continuation in
            pending[prompt.id] = continuation
            Task { [notifier, weak self] in
                guard await notifier.post(prompt) == false else { return }
                self?.finish(id: prompt.id, decision: .notShown)
            }
        }
        timeoutTask.cancel()
        return decision
    }

    public func resolve(id: String, approved: Bool) {
        finish(id: id, decision: approved ? .approved : .rejected)
    }

    public func rejectAll() {
        for id in Array(pending.keys) { finish(id: id, decision: .rejected) }
    }

    private func finish(id: String, decision: ConnectorApprovalDecision) {
        guard let continuation = pending.removeValue(forKey: id) else { return }
        notifier.withdraw(id: id)
        continuation.resume(returning: decision)
    }
}
