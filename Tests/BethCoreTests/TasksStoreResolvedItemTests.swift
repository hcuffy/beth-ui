import Foundation
import Testing

@testable import BethCore

@MainActor
struct TasksStoreResolvedItemTests {
    private let clock = TestClock()

    private func item(_ identifier: String) -> WorkItem {
        var value = WorkItem(
            source: .github, kind: .reviewRequest, identifier: identifier, title: "Title",
            url: URL(string: "https://example.com/\(identifier)") ?? URL(fileURLWithPath: "/"))
        value.updatedAt = Date(timeIntervalSince1970: 1)
        return value
    }

    private func makeStore(_ client: ScriptedTaskClient) -> TasksStore {
        let clock = clock
        return TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .github ? client : nil }, now: { clock.now }))
    }

    @Test func aCompleteSyncDropsAResolvedItemAtOnce() async {
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: [item("!1"), item("!2")]))
        let store = makeStore(client)
        await store.refresh()
        client.set(TaskFetchResult(items: [item("!1")]))
        await store.refresh()
        #expect(store.items.map(\.identifier) == ["!1"])
    }

    @Test func aTruncatedSyncKeepsAMissingItemOnlyForTheRetentionTime() async {
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: [item("!1"), item("!2")]))
        let store = makeStore(client)
        await store.refresh()
        client.set(TaskFetchResult(items: [item("!1")], isTruncated: true))
        clock.advance(by: 60)
        await store.refresh()
        #expect(Set(store.items.map(\.identifier)) == ["!1", "!2"])
        clock.advance(by: TasksStore.incompleteRetention)
        await store.refresh()
        #expect(store.items.map(\.identifier) == ["!1"])
    }

    @Test func aPartialFailureDoesNotKeepAResolvedItemForever() async {
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: [item("!1"), item("!2")]))
        let store = makeStore(client)
        await store.refresh()
        client.set(TaskFetchResult(items: [item("!1")], partialFailure: .rateLimited))
        clock.advance(by: 60)
        await store.refresh()
        #expect(store.items.count == 2)
        for _ in 0..<4 { clock.advance(by: TasksStore.incompleteRetention / 2) }
        await store.refresh()
        #expect(store.items.map(\.identifier) == ["!1"])
    }

    @Test func anItemKeptThroughTruncationIsNotRevivedWhenTheSyncCompletes() async {
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: [item("!1"), item("!2")]))
        let store = makeStore(client)
        await store.refresh()
        client.set(TaskFetchResult(items: [item("!1")], isTruncated: true))
        await store.refresh()
        client.set(TaskFetchResult(items: [item("!1")]))
        await store.refresh()
        #expect(store.items.map(\.identifier) == ["!1"])
    }

    @Test func anItemStillReturnedKeepsItsClockWhileTheSyncStaysTruncated() async {
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: [item("!1"), item("!2")]))
        let store = makeStore(client)
        await store.refresh()
        client.set(TaskFetchResult(items: [item("!1"), item("!2")], isTruncated: true))
        for _ in 0..<4 {
            clock.advance(by: TasksStore.incompleteRetention)
            await store.refresh()
        }
        #expect(store.items.count == 2)
    }
}
