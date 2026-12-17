import Foundation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct ReadElsewhereTests {
    private let clock = TestClock()

    private func makeStore(_ client: any TaskClient) -> TasksStore {
        let clock = clock
        return TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == client.source ? client : nil }, now: { clock.now }))
    }

    private func notification(_ number: Int) -> WorkItem {
        var item = InboxFixtures.workItem(kind: .notification, number: number)
        item.attention = WorkItemAttention(reasons: [.newComment], latestDate: .distantPast, notificationIds: ["github-thread:\(number)"])
        return item
    }

    private func pullRequest(_ number: Int, attention: Bool) -> WorkItem {
        var item = InboxFixtures.workItem(kind: .changeRequest, number: number)
        if attention { item.attention = WorkItemAttention(reasons: [.newComment], latestDate: .distantPast, notificationIds: ["github-thread:9"]) }
        return item
    }

    private func result(_ items: [WorkItem], notificationsFailed: Bool = false) -> TaskFetchResult {
        var value = TaskFetchResult(items: items)
        value.notificationsFailed = notificationsFailed
        return value
    }

    private func badgeCount(_ store: TasksStore) -> Int {
        let inbox = InboxStore(now: { InboxFixtures.base })
        let sources = InboxSources(agents: [], workItems: store.items, slackItems: [])
        return inbox.unseen(inbox.visible(InboxBuilder.entries(sources))).count
    }

    @Test func aThreadReadOnGitHubDropsFromTheBadgeOnTheNextSync() async {
        let client = ScriptedTaskClient(source: .github, result: result([notification(1), notification(2)]))
        let store = makeStore(client)
        await store.refresh()
        #expect(badgeCount(store) == 2)
        client.set(result([notification(2)]))
        await store.refresh()
        #expect(badgeCount(store) == 1)
    }

    @Test func aFailedNotificationsCallKeepsTheNotificationsAlreadyShown() async {
        let client = ScriptedTaskClient(source: .github, result: result([notification(1), notification(2)]))
        let store = makeStore(client)
        await store.refresh()
        client.set(result([], notificationsFailed: true))
        clock.advance()
        await store.refresh()
        #expect(store.items.count == 2)
        client.set(result([notification(2)]))
        await store.refresh()
        #expect(store.items.map(\.identifier) == ["!2"])
    }

    @Test func aFailedNotificationsCallKeepsTheAttentionOfFetchedItems() async {
        let client = ScriptedTaskClient(source: .github, result: result([pullRequest(5, attention: true)]))
        let store = makeStore(client)
        await store.refresh()
        client.set(result([pullRequest(5, attention: false)], notificationsFailed: true))
        await store.refresh()
        #expect(store.items.first?.attention?.notificationIds == ["github-thread:9"])
        client.set(result([pullRequest(5, attention: false)]))
        await store.refresh()
        #expect(store.items.first?.attention == nil)
    }

    @Test func aFailingNotificationsCallDoesNotKeepThemForever() async {
        let client = ScriptedTaskClient(source: .github, result: result([notification(1)]))
        let store = makeStore(client)
        await store.refresh()
        client.set(result([], notificationsFailed: true))
        clock.advance(by: TasksStore.incompleteRetention / 2)
        await store.refresh()
        #expect(store.items.count == 1)
        clock.advance(by: TasksStore.incompleteRetention)
        await store.refresh()
        #expect(store.items.isEmpty)
    }

    @Test func notificationsThatNeverLoadedAreNotInvented() async {
        let client = ScriptedTaskClient(source: .github, result: result([pullRequest(5, attention: false)], notificationsFailed: true))
        let store = makeStore(client)
        await store.refresh()
        #expect(store.items.count == 1)
        #expect(store.items.first?.attention == nil)
    }
}
