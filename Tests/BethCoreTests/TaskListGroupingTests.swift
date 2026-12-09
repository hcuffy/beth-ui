import Foundation
import Testing

@testable import BethCore

struct TaskListGroupingTests {
    private func item(_ identifier: String, kind: WorkItemKind) -> WorkItem {
        WorkItem(
            source: .github, kind: kind, identifier: identifier, title: "Title",
            url: URL(string: "https://example.com/\(identifier)") ?? URL(fileURLWithPath: "/"))
    }

    private var items: [WorkItem] {
        [item("#1", kind: .changeRequest), item("#2", kind: .issue), item("#3", kind: .reviewRequest), item("#4", kind: .issue)]
    }

    @Test func groupsFollowTheFixedKindOrder() {
        let groups = TaskListGrouping.groups(items)
        #expect(groups.map(\.title) == ["Review requests", "Assigned issues", "My pull/merge requests"])
        #expect(groups[1].items.map(\.identifier) == ["#2", "#4"])
    }

    @Test func menuBarListsReviewRequestsThenIssuesWithoutOwnRequests() {
        #expect(TaskListGrouping.menuBarItems(items, limit: 5).map(\.identifier) == ["#3", "#2", "#4"])
        #expect(TaskListGrouping.menuBarItems(items, limit: 2).map(\.identifier) == ["#3", "#2"])
    }

    @Test func adjacentIdMovesAndClamps() {
        let ordered = TaskListGrouping.orderedItems(items).map(\.id)
        let sections = TaskListGrouping.groups(items).map { TaskSection(title: $0.title, items: $0.items) }
        #expect(TaskArrangement.adjacentId(in: sections, from: nil, offset: 1) == ordered.first)
        #expect(TaskArrangement.adjacentId(in: sections, from: ordered[0], offset: 1) == ordered[1])
        #expect(TaskArrangement.adjacentId(in: sections, from: ordered[0], offset: -1) == ordered[0])
        #expect(TaskArrangement.adjacentId(in: sections, from: ordered[3], offset: 1) == ordered[3])
        #expect(TaskArrangement.adjacentId(in: [], from: nil, offset: 1) == nil)
    }

    @Test func onlyPlainHttpsLinksOpenInTheBrowser() {
        #expect(TaskLinkPolicy.browserUrl(URL(string: "https://example.com/a") ?? URL(fileURLWithPath: "/")) != nil)
        #expect(TaskLinkPolicy.browserUrl(URL(string: "http://example.com/a") ?? URL(fileURLWithPath: "/")) == nil)
        #expect(TaskLinkPolicy.browserUrl(URL(string: "file:///etc/hosts") ?? URL(fileURLWithPath: "/")) == nil)
        #expect(TaskLinkPolicy.browserUrl(URL(string: "https://user:pass@example.com/") ?? URL(fileURLWithPath: "/")) == nil)
    }

    @Test func teamKeysAreNormalised() {
        #expect(LinearTeamMapping.normalizedKey(" abc ") == "ABC")
        #expect(LinearTeamMapping.normalizedKey("") == nil)
        #expect(LinearTeamMapping.normalizedKey("a-b") == nil)
        #expect(LinearTeamMapping.normalizedKey("ABCDEFGHIJK") == nil)
    }

    @Test func timerStatesMapToStepOutcomes() {
        #expect(TMetricStore.startTimerOutcome(for: .connected(toolCount: 3)) == .succeeded)
        #expect(TMetricStore.startTimerOutcome(for: .failed(message: "boom")) == .failed("boom"))
        if case .failed = TMetricStore.startTimerOutcome(for: .notLinked) {} else { Issue.record("expected a failure") }
    }
}
