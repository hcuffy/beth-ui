import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class CountingTaskClient: TaskClient, Sendable {
    let source = TaskSource.github
    private let fetches = Mutex(0)

    var fetchCount: Int { fetches.withLock { $0 } }

    func currentAccount() async throws(TaskClientError) -> TaskAccount { TaskAccount(login: "test-user", displayName: "Test User") }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        fetches.withLock { $0 += 1 }
        return []
    }
}

@MainActor
struct TasksStoreBackgroundPollingTests {
    private func makeStore(_ client: CountingTaskClient) -> TasksStore {
        TasksStore(dependencies: TasksStoreDependencies(makeClient: { _ in client }, pollInterval: .milliseconds(15)))
    }

    @Test func backgroundPollingRefreshesWithoutAnyViewer() async {
        let client = CountingTaskClient()
        let store = makeStore(client)
        store.startBackgroundPolling()
        #expect(await waitUntil { client.fetchCount >= 3 })
        store.stopBackgroundPolling()
    }

    @Test func wakingPollsAgainWithoutWaitingForTheInterval() async {
        let client = CountingTaskClient()
        let store = TasksStore(dependencies: TasksStoreDependencies(makeClient: { _ in client }, pollInterval: .seconds(600)))
        store.startBackgroundPolling()
        let perPoll = TaskSource.allCases.count
        #expect(await waitUntil { client.fetchCount == perPoll })
        await settle()
        store.handleWake()
        #expect(await waitUntil { client.fetchCount == perPoll * 2 })
        store.stopBackgroundPolling()
    }

    @Test func backgroundPollingSurvivesTheLastViewerLeaving() async {
        let client = CountingTaskClient()
        let store = makeStore(client)
        store.startBackgroundPolling()
        store.viewerAppeared()
        store.viewerDisappeared()
        let before = client.fetchCount
        #expect(await waitUntil { client.fetchCount >= before + 3 })
        store.stopBackgroundPolling()
    }

    @Test func stoppingBackgroundPollingEndsItWhenNoViewerIsOpen() async {
        let client = CountingTaskClient()
        let store = makeStore(client)
        store.startBackgroundPolling()
        #expect(await waitUntil { client.fetchCount >= 2 })
        store.stopBackgroundPolling()
        try? await Task.sleep(for: .milliseconds(60))
        let stopped = client.fetchCount
        try? await Task.sleep(for: .milliseconds(80))
        #expect(client.fetchCount == stopped)
    }

    @Test func withoutBackgroundPollingTheLastViewerLeavingStopsPolling() async {
        let client = CountingTaskClient()
        let store = makeStore(client)
        store.viewerAppeared()
        #expect(await waitUntil { client.fetchCount >= 2 })
        store.viewerDisappeared()
        try? await Task.sleep(for: .milliseconds(60))
        let stopped = client.fetchCount
        try? await Task.sleep(for: .milliseconds(80))
        #expect(client.fetchCount == stopped)
    }
}
