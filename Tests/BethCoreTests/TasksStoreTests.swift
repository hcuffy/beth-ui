import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class StartBarrier: Sendable {
    private let started = Mutex(0)
    private let reached = Mutex(false)
    let expected: Int

    init(expected: Int) {
        self.expected = expected
    }

    var allStartedTogether: Bool { reached.withLock { $0 } }

    func arrive() async {
        started.withLock { $0 += 1 }
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while ContinuousClock.now < deadline {
            if started.withLock({ $0 }) >= expected {
                reached.withLock { $0 = true }
                return
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }
}

private final class FakeTaskClient: TaskClient, Sendable {
    let source: TaskSource
    private let result: Mutex<Result<[WorkItem], TaskClientError>>
    private let calls = Mutex(0)
    private let barrier: StartBarrier?

    init(source: TaskSource, result: Result<[WorkItem], TaskClientError> = .success([]), barrier: StartBarrier? = nil) {
        self.source = source
        self.barrier = barrier
        self.result = Mutex(result)
    }

    var callCount: Int { calls.withLock { $0 } }

    func set(_ newResult: Result<[WorkItem], TaskClientError>) {
        result.withLock { $0 = newResult }
    }

    func currentAccount() async throws(TaskClientError) -> TaskAccount {
        TaskAccount(login: "test-user", displayName: "Test User")
    }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        calls.withLock { $0 += 1 }
        await barrier?.arrive()
        return try result.withLock { $0 }.get()
    }
}

@MainActor
struct TasksStoreTests {
    private func item(_ identifier: String, source: TaskSource = .github, updated: TimeInterval = 0, title: String = "Title") -> WorkItem {
        var value = WorkItem(
            source: source, kind: .issue, identifier: identifier, title: title,
            url: URL(string: "https://example.com/\(identifier)") ?? URL(fileURLWithPath: "/"))
        value.projectPath = "example/project"
        value.updatedAt = Date(timeIntervalSince1970: updated)
        return value
    }

    private func store(_ clients: [TaskSource: FakeTaskClient], pollInterval: Duration = .seconds(300)) -> TasksStore {
        TasksStore(
            dependencies: TasksStoreDependencies(makeClient: { clients[$0] }, pollInterval: pollInterval, now: { Date(timeIntervalSince1970: 1000) }))
    }

    @Test func unconfiguredSourcesAreMarkedAndLoadedOnesCounted() async {
        let github = FakeTaskClient(source: .github, result: .success([item("#1", updated: 5), item("#2", updated: 9)]))
        let store = store([.github: github])
        await store.refresh()
        #expect(store.sourceStates[.github] == .loaded(count: 2))
        #expect(store.sourceStates[.gitlab] == .notConfigured)
        #expect(store.sourceStates[.linear] == .notConfigured)
        #expect(store.items.map(\.identifier) == ["#2", "#1"])
        #expect(store.lastRefresh == Date(timeIntervalSince1970: 1000))
    }

    @Test func sourcesLoadConcurrentlyAndSortByUpdatedAtDescending() async {
        let barrier = StartBarrier(expected: 3)
        let github = FakeTaskClient(source: .github, result: .success([item("#1", updated: 10)]), barrier: barrier)
        let gitlab = FakeTaskClient(source: .gitlab, result: .success([item("#2", source: .gitlab, updated: 30)]), barrier: barrier)
        let linear = FakeTaskClient(source: .linear, result: .success([item("ABC-3", source: .linear, updated: 20)]), barrier: barrier)
        let store = store([.github: github, .gitlab: gitlab, .linear: linear])
        await store.refresh()
        #expect(barrier.allStartedTogether)
        #expect(store.items.map(\.identifier) == ["#2", "ABC-3", "#1"])
    }

    @Test func failedSourceKeepsItsLastGoodItemsAndOthersStayFresh() async {
        let github = FakeTaskClient(source: .github, result: .success([item("#1", updated: 1)]))
        let linear = FakeTaskClient(source: .linear, result: .success([item("ABC-1", source: .linear, updated: 2)]))
        let store = store([.github: github, .linear: linear])
        await store.refresh()
        github.set(.failure(.rateLimited))
        linear.set(.success([item("ABC-1", source: .linear, updated: 2), item("ABC-2", source: .linear, updated: 3)]))
        await store.refresh()
        #expect(store.sourceStates[.github] == .failed(message: TaskClientError.rateLimited.message))
        #expect(store.sourceStates[.linear] == .loaded(count: 2))
        #expect(store.items.map(\.identifier) == ["ABC-2", "ABC-1", "#1"])
    }

    @Test func removingATokenClearsThatSourcesItems() async {
        let github = FakeTaskClient(source: .github, result: .success([item("#1")]))
        let holder = Mutex<FakeTaskClient?>(github)
        let store = TasksStore(dependencies: TasksStoreDependencies(makeClient: { _ in holder.withLock { $0 } }))
        await store.refresh()
        holder.withLock { $0 = nil }
        await store.refresh()
        #expect(store.items.isEmpty)
        #expect(store.sourceStates[.github] == .notConfigured)
    }

    @Test func newlyAssignedSkipsTheFirstLoadAndReportsLaterAdditions() async {
        let github = FakeTaskClient(source: .github, result: .success([item("#1", updated: 1)]))
        let store = store([.github: github])
        var reported: [[String]] = []
        store.onNewlyAssigned = { reported.append($0.map(\.identifier)) }
        await store.refresh()
        #expect(reported.isEmpty)
        await store.refresh()
        #expect(reported.isEmpty)
        github.set(.success([item("#1", updated: 1), item("#2", updated: 4), item("#3", updated: 6)]))
        await store.refresh()
        #expect(reported == [["#3", "#2"]])
        await store.refresh()
        #expect(reported.count == 1)
    }

    @Test func aSourceLoadedForTheFirstTimeLaterDoesNotNotify() async {
        let github = FakeTaskClient(source: .github, result: .success([item("#1")]))
        let linear = FakeTaskClient(source: .linear, result: .success([item("ABC-1", source: .linear)]))
        let holder = Mutex<FakeTaskClient?>(nil)
        let store = TasksStore(
            dependencies: TasksStoreDependencies(makeClient: { $0 == .github ? github : ($0 == .linear ? holder.withLock { $0 } : nil) }))
        var reported = 0
        store.onNewlyAssigned = { _ in reported += 1 }
        await store.refresh()
        holder.withLock { $0 = linear }
        await store.refresh()
        #expect(reported == 0)
        #expect(store.items.count == 2)
    }

    @Test func failedFirstLoadDoesNotCountAsTheFirstLoad() async {
        let github = FakeTaskClient(source: .github, result: .failure(.unauthorized))
        let store = store([.github: github])
        var reported = 0
        store.onNewlyAssigned = { _ in reported += 1 }
        await store.refresh()
        github.set(.success([item("#1")]))
        await store.refresh()
        #expect(reported == 0)
    }

    @Test func pollingRunsWhileAViewerIsVisibleAndStopsAfter() async {
        let github = FakeTaskClient(source: .github, result: .success([item("#1")]))
        let store = store([.github: github], pollInterval: .milliseconds(20))
        store.viewerAppeared()
        store.viewerAppeared()
        #expect(await waitUntil { github.callCount >= 3 })
        store.viewerDisappeared()
        let whileOneViewerRemains = github.callCount
        #expect(await waitUntil { github.callCount > whileOneViewerRemains })
        store.viewerDisappeared()
        try? await Task.sleep(for: .milliseconds(150))
        let settled = github.callCount
        try? await Task.sleep(for: .milliseconds(150))
        #expect(github.callCount == settled)
    }

    @Test func filteringMatchesEveryTermAcrossFields() {
        var first = item("#12", title: "Fix login crash")
        first.labels = ["Bug"]
        let second = item("ABC-4", source: .linear, title: "Add export")
        let items = [first, second]
        #expect(TasksStore.filtered(items, matching: "").count == 2)
        #expect(TasksStore.filtered(items, matching: "LOGIN bug").map(\.identifier) == ["#12"])
        #expect(TasksStore.filtered(items, matching: "linear").map(\.identifier) == ["ABC-4"])
        #expect(TasksStore.filtered(items, matching: "login export").isEmpty)
    }

    @Test func factoryBuildsClientsOnlyWhenATokenExists() throws {
        let suite = "io.github.hcuffy.beth.tests.tasks-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let secrets = InMemorySecretStore()
        let factory = TaskClientFactory(secrets: secrets, settings: AppSettings(userDefaults: defaults))
        #expect(factory.client(for: .linear) == nil)
        try secrets.saveToken("test-token", for: .linear)
        try secrets.saveToken("test-token", for: .github)
        #expect(factory.client(for: .linear)?.source == .linear)
        #expect(factory.client(for: .github)?.source == .github)
        #expect(factory.client(for: .gitlab) == nil)
    }
}
