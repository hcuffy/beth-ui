import Foundation
import Testing

@testable import BethCore

@MainActor
struct InboxBadgeCountTests {
    private typealias Fixtures = InboxFixtures

    private func commentIssue() -> WorkItem {
        var item = Fixtures.workItem(kind: .issue, number: 20)
        var attention = WorkItemAttention(reasons: [.newComment], latestDate: Fixtures.base, notificationIds: ["n1"])
        attention.commentNotificationIds = ["n1"]
        item.attention = attention
        return item
    }

    private func sources(dropping droppedIdentifiers: Set<String> = []) -> InboxSources {
        let assigned = Fixtures.workItem(kind: .issue, number: 21)
        let items =
            [
                Fixtures.workItem(kind: .reviewRequest, number: 1), Fixtures.workItem(kind: .changeRequest, number: 2),
                Fixtures.workItem(kind: .changeRequest, number: 3, check: .failed), Fixtures.workItem(kind: .notification, number: 4),
                Fixtures.workItem(kind: .notification, number: 5), commentIssue(), assigned,
            ]
            .filter { !droppedIdentifiers.contains($0.identifier) }
        return InboxSources(
            agents: [Fixtures.agent(status: .needsPermission)], workItems: items, slackItems: [Fixtures.conversation(), Fixtures.mention()],
            newIssueIds: [assigned.id], localTasks: [LocalTask(id: "a", title: "A", note: nil, createdAt: Fixtures.base, origin: .remoteConnector)],
            unreadAttentionIds: [commentIssue().id])
    }

    @Test func everyKindOfEntryDropsTheCountByOneWhenItIsOpened() {
        let store = InboxStore(now: { Fixtures.base })
        let entries = store.visible(InboxBuilder.entries(sources()))
        let reasons = Set(entries.map(\.reason))
        #expect(
            reasons == [
                .agentNeedsPermission, .pipelineFailed, .reviewRequested, .assignedChangeRequest, .newAssignment, .newComment, .notification,
                .localTask, .slackMessage, .slackMention,
            ])
        #expect(store.unseen(entries).count == entries.count)
        for (index, entry) in entries.enumerated() {
            store.markSeen(entry)
            #expect(store.unseen(entries).count == entries.count - index - 1)
        }
    }

    @Test func aRevisionChangeBringsAnOpenedEntryBack() {
        let store = InboxStore(now: { Fixtures.base })
        let before = store.visible(InboxBuilder.entries(sources()))
        store.markSeen(before)
        var changed = sources()
        changed.workItems = changed.workItems.map { item in
            guard item.kind == .notification, item.identifier == "!4" else { return item }
            var copy = item
            copy.updatedAt = Fixtures.base.addingTimeInterval(500)
            return copy
        }
        let after = store.unseen(store.visible(InboxBuilder.entries(changed)))
        #expect(after.map(\.reason) == [.notification])
    }

    @Test func anItemResolvedAtTheSourceDropsOnTheNextSyncEvenWhenUnseen() {
        let store = InboxStore(now: { Fixtures.base })
        let first = store.unseen(store.visible(InboxBuilder.entries(sources())))
        let second = store.unseen(store.visible(InboxBuilder.entries(sources(dropping: ["!1", "!4"]))))
        #expect(second.count == first.count - 2)
        #expect(!second.contains { $0.reason == .reviewRequested })
    }

    @Test func twoSyncsOfTheSameDataGiveTheSameIdsWithoutDuplicates() {
        let store = InboxStore(now: { Fixtures.base })
        let first = store.visible(InboxBuilder.entries(sources()))
        let second = store.visible(InboxBuilder.entries(sources()))
        #expect(first.map(\.id) == second.map(\.id))
        #expect(Set(second.map(\.id)).count == second.count)
        store.markSeen(first)
        #expect(store.unseen(second).isEmpty)
    }

    @Test func aRepeatedItemInOneSyncCountsOnce() {
        var repeated = sources()
        repeated.workItems += repeated.workItems
        let entries = InboxBuilder.entries(repeated)
        #expect(entries.count == InboxBuilder.entries(sources()).count)
    }

    @Test func theCountIsTheUnseenUnresolvedEntries() {
        var clock = Fixtures.base
        let store = InboxStore(now: { clock })
        let entries = InboxBuilder.entries(sources())
        store.markDone(entries[0])
        store.snooze(entries[1], until: Fixtures.base.addingTimeInterval(3600))
        store.markSeen(entries[2])
        store.markSeen(entries[0])
        let counted = store.unseen(store.visible(entries))
        #expect(counted.map(\.id) == entries.dropFirst(3).map(\.id))
        clock = Fixtures.base.addingTimeInterval(3601)
        #expect(store.unseen(store.visible(entries)).map(\.id) == ([entries[1]] + entries.dropFirst(3)).map(\.id))
    }
}
