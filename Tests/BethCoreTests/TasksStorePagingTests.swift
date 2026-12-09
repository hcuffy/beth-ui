import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class PagedTaskClient: TaskClient, Sendable {
    let source: TaskSource
    private let result: Mutex<Result<TaskFetchResult, TaskClientError>>

    init(source: TaskSource, result: Result<TaskFetchResult, TaskClientError>) {
        self.source = source
        self.result = Mutex(result)
    }

    func set(_ newResult: Result<TaskFetchResult, TaskClientError>) {
        result.withLock { $0 = newResult }
    }

    func currentAccount() async throws(TaskClientError) -> TaskAccount {
        TaskAccount(login: "test-user", displayName: "Test User")
    }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        try await fetchAssigned().items
    }

    func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult {
        try result.withLock { $0 }.get()
    }
}

@MainActor
struct TasksStorePagingTests {
    private func item(_ identifier: String, updated: TimeInterval) -> WorkItem {
        var value = WorkItem(
            source: .github, kind: .issue, identifier: identifier, title: "Title",
            url: URL(string: "https://example.com/\(identifier)") ?? URL(fileURLWithPath: "/"))
        value.updatedAt = Date(timeIntervalSince1970: updated)
        return value
    }

    private func store(_ client: PagedTaskClient) -> TasksStore {
        TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .github ? client : nil }, now: { Date(timeIntervalSince1970: 1000) }))
    }

    @Test func aNormalFetchIsLoadedWithoutAHint() async {
        let client = PagedTaskClient(source: .github, result: .success(TaskFetchResult(items: [item("#1", updated: 1)])))
        let store = store(client)
        await store.refresh()
        #expect(store.sourceStates[.github] == .loaded(count: 1))
        #expect(store.truncatedCounts.isEmpty)
    }

    @Test func aTruncatedFetchKeepsItemsAndReportsTheCount() async {
        let items = [item("#1", updated: 1), item("#2", updated: 2)]
        let client = PagedTaskClient(source: .github, result: .success(TaskFetchResult(items: items, isTruncated: true)))
        let store = store(client)
        await store.refresh()
        #expect(store.sourceStates[.github] == .loaded(count: 2))
        #expect(store.truncatedCounts == [.github: 2])
        #expect(store.items.count == 2)
        client.set(.success(TaskFetchResult(items: items)))
        await store.refresh()
        #expect(store.truncatedCounts.isEmpty)
    }

    @Test func aPartialFailureKeepsItemsAndShowsTheErrorState() async {
        let items = [item("#1", updated: 1), item("#2", updated: 2)]
        let client = PagedTaskClient(source: .github, result: .success(TaskFetchResult(items: items, partialFailure: .rateLimited)))
        let store = store(client)
        await store.refresh()
        #expect(store.sourceStates[.github] == .failed(message: TaskClientError.rateLimited.message))
        #expect(store.items.map(\.identifier) == ["#2", "#1"])
    }
}
