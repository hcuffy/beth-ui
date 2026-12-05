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

    private struct PendingApproval {
        var decision: ConnectorApprovalDecision?
        var continuation: CheckedContinuation<ConnectorApprovalDecision, Never>?
        var timer: DispatchWorkItem?
    }

    private var pending: [String: PendingApproval] = [:]
    private let notifier: any ConnectorApprovalNotifying
    private let timeout: Duration

    public init(notifier: any ConnectorApprovalNotifying, timeout: Duration = .seconds(ConnectorLimits.approvalTimeoutSeconds)) {
        self.notifier = notifier
        self.timeout = timeout
    }

    public nonisolated static func safeSummary(_ text: String) -> String {
        let words = ControlCharacterSanitizer.singleLine(text).split(separator: " ", omittingEmptySubsequences: true)
        let cleaned = words.map { word in SecretDetector.containsSecretLikeValue(String(word)) ? hiddenValue : String(word) }
        return String(cleaned.joined(separator: " ").prefix(summaryLimit))
    }

    public func requestApproval(tool: ConnectorTool, summary: String) async -> ConnectorApprovalDecision {
        let prompt = ConnectorApprovalPrompt(id: UUID().uuidString, title: tool.title, summary: Self.safeSummary(summary))
        pending[prompt.id] = PendingApproval(timer: startTimer(for: prompt.id))
        if await notifier.post(prompt) == false {
            finish(id: prompt.id, decision: .notShown)
        }
        return await withCheckedContinuation { continuation in
            guard let entry = pending[prompt.id] else {
                continuation.resume(returning: .rejected)
                return
            }
            guard let decision = entry.decision else {
                pending[prompt.id]?.continuation = continuation
                return
            }
            pending.removeValue(forKey: prompt.id)
            continuation.resume(returning: decision)
        }
    }

    public func resolve(id: String, approved: Bool) {
        finish(id: id, decision: approved ? .approved : .rejected)
    }

    public func rejectAll() {
        for id in Array(pending.keys) { finish(id: id, decision: .rejected) }
    }

    private func startTimer(for id: String) -> DispatchWorkItem {
        let timer = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.finish(id: id, decision: .timedOut) }
        }
        let components = timeout.components
        let seconds = Double(components.seconds) + Double(components.attoseconds) / 1_000_000_000_000_000_000
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: timer)
        return timer
    }

    private func finish(id: String, decision: ConnectorApprovalDecision) {
        guard var entry = pending[id], entry.decision == nil else { return }
        entry.timer?.cancel()
        entry.timer = nil
        notifier.withdraw(id: id)
        guard let continuation = entry.continuation else {
            entry.decision = decision
            pending[id] = entry
            return
        }
        pending.removeValue(forKey: id)
        continuation.resume(returning: decision)
    }
}
