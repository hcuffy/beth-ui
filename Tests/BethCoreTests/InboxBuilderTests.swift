import Foundation
import Testing

@testable import BethCore

struct InboxBuilderTests {
    private typealias Fixtures = InboxFixtures

    @Test func ranksByReasonThenNewestFirst() {
        let sources = InboxSources(
            agents: [
                Fixtures.agent(id: SessionFixtures.firstId, status: .waitingForReply),
                Fixtures.agent(id: SessionFixtures.secondId, status: .needsPermission),
                Fixtures.agent(id: SessionFixtures.thirdId, status: .working),
            ],
            workItems: [
                Fixtures.workItem(kind: .changeRequest, number: 1),
                Fixtures.workItem(kind: .reviewRequest, number: 2, updated: Fixtures.base.addingTimeInterval(10)),
                Fixtures.workItem(kind: .reviewRequest, number: 3, updated: Fixtures.base.addingTimeInterval(20)),
                Fixtures.workItem(kind: .changeRequest, number: 4, check: .failed),
            ],
            slackItems: [Fixtures.conversation(), Fixtures.mention()]
        )
        let reasons = InboxBuilder.entries(sources).map(\.reason)
        #expect(
            reasons == [
                .agentNeedsPermission, .agentWaiting, .pipelineFailed, .reviewRequested, .reviewRequested, .assignedChangeRequest,
                .slackMention, .slackMessage,
            ])
        let reviewIds = InboxBuilder.entries(sources).filter { $0.reason == .reviewRequested }.map(\.id)
        #expect(reviewIds.first?.hasSuffix(":!3") == true)
    }

    @Test func idsUseTheSourcePrefixes() {
        let sources = InboxSources(
            agents: [Fixtures.agent(status: .waitingForReply)], workItems: [Fixtures.workItem(kind: .reviewRequest)],
            slackItems: [Fixtures.conversation()])
        let ids = InboxBuilder.entries(sources).map(\.id)
        #expect(ids.contains("agent:\(SessionFixtures.firstId)"))
        #expect(ids.contains { $0.hasPrefix("task:github:reviewRequest:") })
        #expect(ids.contains("slack:dm:D000A"))
    }

    private func commented(_ source: TaskSource, ids: [String], reason: WorkItemAttentionReason = .newComment) -> WorkItem {
        var item = Fixtures.workItem(source: source, kind: .issue, number: 7)
        item.attention = WorkItemAttention(reasons: [reason], latestDate: Fixtures.base, notificationIds: ids)
        return item
    }

    private func unread(_ item: WorkItem) -> [InboxEntry] {
        InboxBuilder.entries(InboxSources(agents: [], workItems: [item], slackItems: [], unreadAttentionIds: [item.id]))
    }

    @Test func linearIssueWithUnreadCommentIsInTheInbox() {
        let entries = unread(commented(.linear, ids: ["L1"]))
        #expect(entries.map(\.reason) == [.newComment])
        #expect(entries.first?.revision == "comment:L1")
    }

    @Test func githubIssueWithUnreadCommentIsInTheInbox() throws {
        let entries = unread(commented(.github, ids: ["github-thread:7"]))
        let entry = try #require(entries.first)
        #expect(entries.count == 1)
        #expect(entry.reason == .newComment)
        #expect(entry.revision == "comment:github-thread:7")
        #expect(InboxPrimaryAction(entry) == .open)
    }

    @Test func linearIssueAssignedViaNotificationIsNewAssignment() {
        let entries = unread(commented(.linear, ids: ["L1"], reason: .newlyAssigned))
        #expect(entries.map(\.reason) == [.newAssignment])
        #expect(entries.first?.revision == "assigned:L1")
    }

    @Test func seenAttentionIsNotInTheInbox() {
        let sources = InboxSources(agents: [], workItems: [commented(.linear, ids: ["L1"])], slackItems: [])
        #expect(InboxBuilder.entries(sources).isEmpty)
    }

    @Test func newCommentChangesRevision() {
        let first = unread(commented(.linear, ids: ["L1"])).first?.revision
        let second = unread(commented(.linear, ids: ["L1", "L2"])).first?.revision
        #expect(first != nil)
        #expect(first != second)
    }

    @Test func linearReviewRequestIsIncluded() {
        let sources = InboxSources(agents: [], workItems: [Fixtures.workItem(source: .linear, kind: .reviewRequest)], slackItems: [])
        #expect(InboxBuilder.entries(sources).map(\.reason) == [.reviewRequested])
    }

    @Test func draftsAndIssuesAreExcluded() {
        let sources = InboxSources(
            agents: [],
            workItems: [
                Fixtures.workItem(kind: .reviewRequest, number: 1, draft: true),
                Fixtures.workItem(kind: .changeRequest, number: 2, draft: true),
                Fixtures.workItem(source: .gitlab, kind: .issue, number: 3),
            ], slackItems: [])
        #expect(InboxBuilder.entries(sources).isEmpty)
    }

    @Test func pullRequestBothAssignedAndRequestedShowsOnce() {
        let sources = InboxSources(
            agents: [],
            workItems: [
                Fixtures.workItem(kind: .changeRequest, number: 5),
                Fixtures.workItem(kind: .reviewRequest, number: 5),
                Fixtures.workItem(source: .gitlab, kind: .reviewRequest, number: 5),
            ],
            slackItems: [])
        #expect(InboxBuilder.entries(sources).map(\.reason) == [.reviewRequested, .reviewRequested])
    }

    @Test func failedPipelineBeatsReviewRequest() {
        let sources = InboxSources(
            agents: [],
            workItems: [
                Fixtures.workItem(kind: .reviewRequest, number: 1),
                Fixtures.workItem(source: .gitlab, kind: .changeRequest, number: 2, check: .failed),
            ],
            slackItems: [])
        #expect(InboxBuilder.entries(sources).map(\.reason) == [.pipelineFailed, .reviewRequested])
    }

    @Test func idleAndWorkingAgentsAreExcluded() {
        let sources = InboxSources(
            agents: [Fixtures.agent(status: .working), Fixtures.agent(id: SessionFixtures.secondId, status: .doneUnseen)], workItems: [],
            slackItems: [])
        #expect(InboxBuilder.entries(sources).isEmpty)
    }

    @Test func revisionsChangeWithTheirInputs() throws {
        let before = Fixtures.workItem(kind: .changeRequest, check: .running)
        let after = Fixtures.workItem(kind: .changeRequest, check: .failed)
        let first = try #require(InboxBuilder.entries(InboxSources(agents: [], workItems: [before], slackItems: [])).first)
        let second = try #require(InboxBuilder.entries(InboxSources(agents: [], workItems: [after], slackItems: [])).first)
        #expect(first.revision != second.revision)
        let conversation = try #require(
            InboxBuilder.entries(InboxSources(agents: [], workItems: [], slackItems: [Fixtures.conversation(unread: 2)])).first)
        #expect(conversation.revision == "1700000000.000100:2")
    }

    @Test func notificationsBecomeEntriesInTheAssignmentRank() {
        let item = InboxFixtures.workItem(kind: .notification, number: 31)
        let entries = InboxBuilder.entries(InboxSources(agents: [], workItems: [item], slackItems: []))
        #expect(entries.map(\.reason) == [.notification])
        #expect(InboxPrimaryAction(entries[0]) == .open)
        #expect(InboxSummary.line(entries) == "Inbox: 1 notification")
    }

    @Test func commentAndNotificationSummaryLine() {
        let notification = InboxFixtures.workItem(kind: .notification, number: 31)
        let comment = commented(.linear, ids: ["L1"])
        let sources = InboxSources(agents: [], workItems: [notification, comment], slackItems: [], unreadAttentionIds: [comment.id])
        #expect(InboxSummary.line(InboxBuilder.entries(sources)) == "Inbox: 1 new comment · 1 notification")
    }
}
