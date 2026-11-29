import Foundation
import Testing

@testable import BethCore

@MainActor
final class FakeApprovalNotifier: ConnectorApprovalNotifying {
    private(set) var prompts: [ConnectorApprovalPrompt] = []
    private(set) var withdrawn: [String] = []
    var onPost: (@MainActor (ConnectorApprovalPrompt) -> Void)?

    var isDelivered = true

    func post(_ prompt: ConnectorApprovalPrompt) async -> Bool {
        prompts.append(prompt)
        onPost?(prompt)
        return isDelivered
    }

    func withdraw(id: String) {
        withdrawn.append(id)
    }
}

@MainActor
struct ConnectorApprovalGateTests {
    private let writeTool = ConnectorTool(name: "add_task", title: "Add a task", description: "x", isWrite: true)

    @Test func approveReturnsTrueAndWithdrawsTheNotification() async {
        let notifier = FakeApprovalNotifier()
        let gate = ConnectorApprovalGate(notifier: notifier, timeout: .seconds(60))
        notifier.onPost = { gate.resolve(id: $0.id, approved: true) }
        #expect(await gate.requestApproval(tool: writeTool, summary: "Buy milk") == .approved)
        #expect(notifier.prompts.first?.title == "Add a task")
        #expect(notifier.prompts.first?.summary == "Buy milk")
        #expect(notifier.withdrawn.count == 1)
    }

    @Test func rejectReturnsFalse() async {
        let notifier = FakeApprovalNotifier()
        let gate = ConnectorApprovalGate(notifier: notifier, timeout: .seconds(60))
        notifier.onPost = { gate.resolve(id: $0.id, approved: false) }
        #expect(await gate.requestApproval(tool: writeTool, summary: "Buy milk") == .rejected)
    }

    @Test func noAnswerRejectsAfterTheTimeout() async {
        let notifier = FakeApprovalNotifier()
        let gate = ConnectorApprovalGate(notifier: notifier, timeout: .milliseconds(30))
        #expect(await gate.requestApproval(tool: writeTool, summary: "Buy milk") == .timedOut)
        #expect(notifier.withdrawn.count == 1)
    }

    @Test func aNotificationThatCannotBeShownEndsAtOnceAsNotShown() async {
        let notifier = FakeApprovalNotifier()
        notifier.isDelivered = false
        let gate = ConnectorApprovalGate(notifier: notifier, timeout: .seconds(60))
        #expect(await gate.requestApproval(tool: writeTool, summary: "Buy milk") == .notShown)
        #expect(notifier.withdrawn.count == 1)
    }

    @Test func defaultTimeoutIsOneHundredTwentySeconds() {
        #expect(ConnectorLimits.approvalTimeoutSeconds == 120)
    }

    @Test func quittingRejectsEverythingPending() async {
        let notifier = FakeApprovalNotifier()
        let gate = ConnectorApprovalGate(notifier: notifier, timeout: .seconds(60))
        notifier.onPost = { _ in Task { @MainActor in gate.rejectAll() } }
        #expect(await gate.requestApproval(tool: writeTool, summary: "Buy milk") == .rejected)
    }

    @Test func lateOrUnknownAnswersAreIgnored() async {
        let notifier = FakeApprovalNotifier()
        let gate = ConnectorApprovalGate(notifier: notifier, timeout: .milliseconds(20))
        _ = await gate.requestApproval(tool: writeTool, summary: "x")
        gate.resolve(id: "unknown", approved: true)
        #expect(notifier.withdrawn.count == 1)
    }

    @Test func summaryNeverShowsSecretLikeValuesAndIsShort() {
        let summary = ConnectorApprovalGate.safeSummary("Add task with \(TestSecrets.githubToken) and\nsecond line")
        #expect(!summary.contains("ghp_"))
        #expect(summary.contains(ConnectorApprovalGate.hiddenValue))
        #expect(!summary.contains("\n"))
        #expect(ConnectorApprovalGate.safeSummary(String(repeating: "word ", count: 200)).count <= 200)
    }
}
