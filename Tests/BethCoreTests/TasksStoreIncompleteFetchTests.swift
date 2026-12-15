import Foundation
import Testing

@testable import BethCore

@MainActor
struct TasksStoreIncompleteFetchTests {
    private let clock = TestClock()

    private func item(_ identifier: String, kind: WorkItemKind = .issue) -> WorkItem {
        var value = WorkItem(
            source: .github, kind: kind, identifier: identifier, title: "Title",
            url: URL(string: "https://example.com/\(identifier)") ?? URL(fileURLWithPath: "/"))
        value.updatedAt = Date(timeIntervalSince1970: 1)
        return value
    }

    private func everything() -> [WorkItem] {
        (1...120).map { item("#\($0)") } + (1...30).map { item("!\($0)", kind: .changeRequest) }
    }

    private func makeStore(_ client: ScriptedTaskClient) -> TasksStore {
        let clock = clock
        return TasksStore(
            dependencies: TasksStoreDependencies(
                makeClient: { $0 == .github ? client : nil },
                now: { clock.now }))
    }

    private func advance() {
        clock.advance()
    }

    @Test func aPartialFailureThenARecoveryDoesNotMakeItemsLookNew() async {
        let all = everything()
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: all))
        let store = makeStore(client)
        var assigned: [[WorkItem]] = []
        store.onNewlyAssigned = { assigned.append($0) }
        await store.refresh()
        let firstSeenDates = Dictionary(uniqueKeysWithValues: store.items.map { ($0.id, $0.assignedAt) })
        advance()
        client.set(TaskFetchResult(items: Array(all.prefix(50)), partialFailure: .rateLimited))
        await store.refresh()
        #expect(assigned.isEmpty)
        #expect(store.items.count == all.count)
        #expect(store.sourceStates[.github] == .failed(message: TaskClientError.rateLimited.message))
        advance()
        client.set(TaskFetchResult(items: all))
        await store.refresh()
        #expect(assigned.isEmpty)
        #expect(store.items.count == all.count)
        #expect(Dictionary(uniqueKeysWithValues: store.items.map { ($0.id, $0.assignedAt) }) == firstSeenDates)
    }

    @Test func aTruncatedFetchKeepsMissingItemsAndTheirFirstSeenDates() async {
        let all = everything()
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: all))
        let store = makeStore(client)
        var assigned: [[WorkItem]] = []
        store.onNewlyAssigned = { assigned.append($0) }
        await store.refresh()
        let firstSeenDates = Dictionary(uniqueKeysWithValues: store.items.map { ($0.id, $0.assignedAt) })
        advance()
        client.set(TaskFetchResult(items: Array(all.suffix(100)), isTruncated: true))
        await store.refresh()
        #expect(assigned.isEmpty)
        #expect(store.items.count == all.count)
        advance()
        client.set(TaskFetchResult(items: all))
        await store.refresh()
        #expect(assigned.isEmpty)
        #expect(Dictionary(uniqueKeysWithValues: store.items.map { ($0.id, $0.assignedAt) }) == firstSeenDates)
    }

    @Test func aCompleteFetchStillDropsUnassignedItems() async {
        let all = everything()
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: all))
        let store = makeStore(client)
        await store.refresh()
        client.set(TaskFetchResult(items: Array(all.prefix(10))))
        await store.refresh()
        #expect(store.items.count == 10)
    }

    @Test func aNewItemSeenDuringAnIncompleteFetchIsNotAnnounced() async {
        let client = ScriptedTaskClient(source: .github, result: TaskFetchResult(items: [item("#1")]))
        let store = makeStore(client)
        var assigned: [[String]] = []
        store.onNewlyAssigned = { assigned.append($0.map(\.identifier)) }
        await store.refresh()
        client.set(TaskFetchResult(items: [item("#1"), item("#2")], partialFailure: .rateLimited))
        await store.refresh()
        #expect(assigned.isEmpty)
        client.set(TaskFetchResult(items: [item("#1"), item("#2")]))
        await store.refresh()
        #expect(assigned.isEmpty)
    }
}
