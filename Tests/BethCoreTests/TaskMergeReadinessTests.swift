import Foundation
import Testing

@testable import BethCore

struct TaskMergeReadinessTests {
    private static func pullRequest(
        number: Int = 1, source: TaskSource = .github, kind: WorkItemKind = .changeRequest, decision: ReviewDecision? = .approved,
        check: CheckStatus? = .passed, draft: Bool = false, state: String = "open", updated: TimeInterval = 0
    ) -> WorkItem {
        var item = InboxFixtures.workItem(
            source: source, kind: kind, number: number, updated: Date(timeIntervalSince1970: updated), check: check, draft: draft)
        item.review = ReviewSummary(approvals: decision == .approved ? 1 : 0, decision: decision)
        item.state = state
        return item
    }

    @Test func approvedGreenOpenPullRequestIsWaiting() {
        #expect(Self.pullRequest().isWaitingForMyMerge)
    }

    @Test(arguments: [
        ("changes requested", Self.pullRequest(decision: .changesRequested)),
        ("review required", Self.pullRequest(decision: .reviewRequired)),
        ("no review", Self.pullRequest(decision: nil)),
        ("failed checks", Self.pullRequest(check: .failed)),
        ("running checks", Self.pullRequest(check: .running)),
        ("no checks", Self.pullRequest(check: nil)),
        ("draft", Self.pullRequest(draft: true)),
        ("merged", Self.pullRequest(state: "merged")),
        ("closed", Self.pullRequest(state: "closed")),
        ("gitlab", Self.pullRequest(source: .gitlab)),
        ("review request, not mine", Self.pullRequest(kind: .reviewRequest)),
        ("issue", Self.pullRequest(kind: .issue)),
    ])
    func notWaiting(_ name: String, _ item: WorkItem) {
        #expect(!item.isWaitingForMyMerge, "\(name)")
    }

    @Test func scopeFiltersAndSortsNewestFirst() {
        let items = [
            Self.pullRequest(number: 1, updated: 100), Self.pullRequest(number: 2, check: .failed), Self.pullRequest(number: 3, updated: 300),
            Self.pullRequest(number: 4, kind: .reviewRequest),
        ]
        #expect(TaskScope.waitingForMerge.apply(to: items).map(\.identifier) == ["!3", "!1"])
        #expect(TaskScope.all.apply(to: items) == items)
    }

    @Test func countsCoverEachList() {
        let items = [
            Self.pullRequest(number: 1), Self.pullRequest(number: 2, check: .failed), Self.pullRequest(number: 3, kind: .reviewRequest),
            Self.pullRequest(number: 4, kind: .reviewRequest), InboxFixtures.workItem(kind: .issue, number: 5),
        ]
        let counts = TaskListCounts(items)
        #expect(counts == TaskListCounts(items))
        #expect(counts.waitingForMerge == 1)
        #expect(counts.reviewRequests == 2)
        #expect(counts.assignedIssues == 1)
        #expect(TaskListCounts([]).isEmpty)
    }
}
