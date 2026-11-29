import Foundation
import Testing

@testable import BethCore

struct InboxSummaryTests {
    private typealias Fixtures = InboxFixtures

    private var entries: [InboxEntry] {
        InboxBuilder.entries(
            InboxSources(
                agents: [Fixtures.agent(status: .needsPermission)],
                workItems: [
                    Fixtures.workItem(kind: .reviewRequest, number: 1), Fixtures.workItem(kind: .reviewRequest, number: 2),
                    Fixtures.workItem(kind: .changeRequest, number: 3, check: .failed),
                ], slackItems: [Fixtures.mention()]))
    }

    @Test func lineListsCountsInRankOrder() {
        #expect(InboxSummary.line(entries) == "Inbox: 1 agent waiting · 1 failed pipeline · 2 reviews · 1 Slack message")
    }

    @Test func emptyInboxHasNoLine() {
        #expect(InboxSummary.line([]) == nil)
    }

    @Test func sectionsFollowGroupOrder() {
        #expect(InboxSummary.sections(entries).map(\.group) == [.agents, .pipelines, .reviews, .slack])
    }

    @Test func adjacentIdClampsAtTheEnds() throws {
        let ids = entries.map(\.id)
        #expect(InboxSummary.adjacentId(in: entries, from: nil, offset: 1) == ids.first)
        #expect(InboxSummary.adjacentId(in: entries, from: nil, offset: -1) == ids.last)
        #expect(InboxSummary.adjacentId(in: entries, from: ids.first, offset: -1) == ids.first)
        #expect(InboxSummary.adjacentId(in: entries, from: ids.first, offset: 1) == ids[1])
        #expect(InboxSummary.adjacentId(in: [], from: nil, offset: 1) == nil)
    }
}
