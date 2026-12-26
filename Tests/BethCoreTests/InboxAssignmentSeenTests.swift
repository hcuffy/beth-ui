import Foundation
import Testing

@testable import BethCore

@MainActor
struct InboxAssignmentSeenTests {
    private let probe = InboxCommandProbe()
    private let lastAction = LastActionUndo()

    private func assignedIssue(source: TaskSource) -> WorkItem {
        var item = InboxFixtures.workItem(source: source, kind: .issue, number: 4)
        item.attention = WorkItemAttention(reasons: [.newlyAssigned], latestDate: InboxFixtures.base, notificationIds: ["n1"])
        return item
    }

    private func loadedTasks(source: TaskSource) async -> TasksStore {
        let client = ScriptedTaskClient(source: source, result: TaskFetchResult(items: [assignedIssue(source: source)]))
        let tasks = TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == source ? client : nil }))
        await tasks.refresh()
        return tasks
    }

    private func entries(_ tasks: TasksStore, newIssueIds: Set<String> = []) -> [InboxEntry] {
        let sources = InboxSources(
            agents: [], workItems: tasks.items, slackItems: [], newIssueIds: newIssueIds,
            unreadAttentionIds: Set(tasks.items.filter(tasks.needsAttention).map(\.id)))
        return probe.inbox.visible(InboxBuilder.entries(sources))
    }

    private func reader(_ tasks: TasksStore) -> InboxReader {
        let slack = SlackStore(dependencies: SlackStoreDependencies(makeClient: { nil }))
        return InboxReader(inbox: probe.inbox, tasks: tasks, slack: slack)
    }

    @Test func aSeenNewAssignmentStaysSeenAfterItsNotificationIsMarkedSeen() async throws {
        let tasks = await loadedTasks(source: .github)
        let ids = Set(tasks.items.map(\.id))
        let selected = entries(tasks, newIssueIds: ids)
        reader(tasks).select(id: selected.first?.id, in: selected)
        tasks.markSeen(try #require(tasks.items.first))
        let after = entries(tasks, newIssueIds: ids)
        #expect(after.map(\.revision) == ["assigned"])
        #expect(probe.inbox.unseen(after).isEmpty)
    }

    @Test(arguments: [TaskSource.linear, .github])
    func anUndoneNotificationAssignmentStaysVisibleWhenSelected(source: TaskSource) async {
        let tasks = await loadedTasks(source: source)
        var dependencies = InboxCommandRunner.Dependencies(
            inbox: probe.inbox, localTasks: probe.localTasks, open: { _ in }, dismissFocus: { _ in })
        dependencies.lastAction = lastAction
        let before = entries(tasks)
        _ = InboxCommandRunner(dependencies).run(.done, in: InboxList(entries: before, selectedId: before.first?.id))
        #expect(entries(tasks).isEmpty)
        let restored = lastAction.undo()?.selectedId
        reader(tasks).select(id: restored, in: entries(tasks))
        #expect(entries(tasks).map(\.id) == before.map(\.id))
    }
}
