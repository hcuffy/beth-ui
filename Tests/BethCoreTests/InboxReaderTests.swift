import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class NotificationClient: TaskNotificationClient, Sendable {
    let source = TaskSource.github
    private let items: Mutex<[WorkItem]>
    private let failure: Mutex<TaskClientError?>
    private let attempts = Mutex<[String]>([])
    private let fetches = Mutex(0)

    init(items: [WorkItem], failure: TaskClientError? = nil) {
        self.items = Mutex(items)
        self.failure = Mutex(failure)
    }

    var attemptedIdentifiers: [String] { attempts.withLock { $0 } }
    var fetchCount: Int { fetches.withLock { $0 } }

    func currentAccount() async throws(TaskClientError) -> TaskAccount { TaskAccount(login: "test-user", displayName: "Test User") }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        fetches.withLock { $0 += 1 }
        return items.withLock { $0 }
    }

    func markNotificationsRead(for item: WorkItem) async throws(TaskClientError) {
        attempts.withLock { $0.append(item.identifier) }
        if let error = failure.withLock({ $0 }) { throw error }
        items.withLock { list in list.removeAll { $0.identifier == item.identifier } }
    }
}

@MainActor
struct InboxReaderTests {
    private let now = InboxFixtures.base

    private func notification(_ number: Int) -> WorkItem {
        var item = InboxFixtures.workItem(kind: .notification, number: number)
        item.attention = WorkItemAttention(reasons: [.newComment], latestDate: now, notificationIds: ["github-thread:\(number)"])
        return item
    }

    private func makeTasks(_ client: NotificationClient) -> TasksStore {
        TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .github ? client : nil }, now: { now }))
    }

    private func entries(_ tasks: TasksStore, _ inbox: InboxStore) -> [InboxEntry] {
        inbox.visible(InboxBuilder.entries(InboxSources(agents: [], workItems: tasks.items, slackItems: [])))
    }

    @Test func openingANotificationMarksItSeenAndReadOnGitHub() async {
        let client = NotificationClient(items: [notification(1), notification(2)])
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let opened = entries(tasks, inbox)[0]
        await InboxReader(inbox: inbox, tasks: tasks).open(opened)
        #expect(client.attemptedIdentifiers.count == 1)
        #expect(inbox.isSeen(opened))
        #expect(entries(tasks, inbox).count == 1)
        #expect(inbox.unseen(entries(tasks, inbox)).count == 1)
    }

    @Test func openingStillLowersTheCountWhenGitHubRefuses() async {
        let client = NotificationClient(items: [notification(1), notification(2)], failure: .forbidden)
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let opened = entries(tasks, inbox)[0]
        await InboxReader(inbox: inbox, tasks: tasks).open(opened)
        #expect(client.attemptedIdentifiers.count == 1)
        #expect(inbox.isSeen(opened))
        #expect(entries(tasks, inbox).count == 2)
        #expect(inbox.unseen(entries(tasks, inbox)).count == 1)
    }

    @Test func aRefusedThreadComesBackUnseenAfterNewActivity() async {
        let client = NotificationClient(items: [notification(1)], failure: .forbidden)
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        await InboxReader(inbox: inbox, tasks: tasks).open(entries(tasks, inbox)[0])
        var newer = notification(1)
        newer.updatedAt = now.addingTimeInterval(600)
        let changed = InboxBuilder.entries(InboxSources(agents: [], workItems: [newer], slackItems: []))
        #expect(inbox.unseen(changed).count == 1)
    }

    @Test func openingAnEntryThatIsNotANotificationNeverCallsGitHub() async {
        let review = InboxFixtures.workItem(kind: .reviewRequest, number: 9)
        let client = NotificationClient(items: [review])
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let opened = entries(tasks, inbox)[0]
        await InboxReader(inbox: inbox, tasks: tasks).open(opened)
        #expect(client.attemptedIdentifiers.isEmpty)
        #expect(inbox.isSeen(opened))
    }

    @Test func selectingMarksSeenWithoutTouchingGitHub() async {
        let client = NotificationClient(items: [notification(1)])
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let selected = entries(tasks, inbox)[0]
        InboxReader(inbox: inbox, tasks: tasks).select(selected)
        #expect(inbox.isSeen(selected))
        #expect(client.attemptedIdentifiers.isEmpty)
    }

    @Test func markAllReadClearsTheCountAndRefreshesOnce() async {
        let client = NotificationClient(items: (1...4).map(notification))
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let before = client.fetchCount
        await InboxReader(inbox: inbox, tasks: tasks).markAllRead(entries(tasks, inbox))
        #expect(client.attemptedIdentifiers.count == 4)
        #expect(client.fetchCount == before + 1)
        #expect(inbox.unseen(entries(tasks, inbox)).isEmpty)
    }

    @Test func markAllReadStopsCallingGitHubAfterARefusalButStillClearsTheCount() async {
        let client = NotificationClient(items: (1...4).map(notification), failure: .forbidden)
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let all = entries(tasks, inbox)
        await InboxReader(inbox: inbox, tasks: tasks).markAllRead(all)
        #expect(client.attemptedIdentifiers.count == 1)
        #expect(inbox.unseen(all).isEmpty)
    }
}
