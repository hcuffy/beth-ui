import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class FailableTaskClient: TaskClient, Sendable {
    let source: TaskSource
    private let failure: Mutex<TaskClientError?>
    private let fetches = Mutex(0)

    init(source: TaskSource, failure: TaskClientError?) {
        self.source = source
        self.failure = Mutex(failure)
    }

    var fetchCount: Int { fetches.withLock { $0 } }

    func succeed() { failure.withLock { $0 = nil } }

    func currentAccount() async throws(TaskClientError) -> TaskAccount { TaskAccount(login: "test-user", displayName: "Test User") }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        fetches.withLock { $0 += 1 }
        if let error = failure.withLock({ $0 }) { throw error }
        return []
    }
}

@MainActor
struct TasksStoreSupervisionTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func makeStore(_ clients: [FailableTaskClient], supervisor: FeatureSupervisor? = nil) -> TasksStore {
        var dependencies = TasksStoreDependencies(
            makeClient: { source in clients.first { $0.source == source } }, now: { supervisionClock })
        dependencies.supervisor = supervisor ?? self.supervisor
        let sleeper = sleeper
        dependencies.sleep = { try await sleeper.sleep($0) }
        return TasksStore(dependencies: dependencies)
    }

    @Test func aRejectedTokenOnEverySourceFaultsTasksAtOnce() async {
        let store = makeStore([FailableTaskClient(source: .github, failure: .unauthorized)])
        await store.refresh()
        #expect(supervisor.health(of: .tasks).isFaulted)
        #expect(supervisor.health(of: .tasks).faultReport?.message == TaskClientError.unauthorized.message)
        #expect(store.sourceStates[.github] == .failed(message: TaskClientError.unauthorized.message))
    }

    @Test func oneFailingSourceDoesNotFaultWhileAnotherLoads() async {
        let store = makeStore([
            FailableTaskClient(source: .github, failure: .unauthorized), FailableTaskClient(source: .gitlab, failure: nil),
        ])
        await store.refresh()
        #expect(supervisor.health(of: .tasks) == .running)
        #expect(store.sourceStates[.gitlab] == .loaded(count: 0))
    }

    @Test func noConfiguredSourceIsNotAFailure() async {
        let store = makeStore([])
        await store.refresh()
        #expect(supervisor.health(of: .tasks) == .running)
    }

    @Test func transientFailuresClimbTheLadderThenTasksFaults() async {
        let client = FailableTaskClient(source: .github, failure: .http(status: 500))
        let store = makeStore([client])
        store.startBackgroundPolling()
        for step in 1...4 {
            #expect(await eventually { sleeper.durations.count == step })
            sleeper.wake()
        }
        #expect(await eventually { supervisor.health(of: .tasks).isFaulted })
        #expect(await eventually { sleeper.durations == [.seconds(30), .seconds(120), .seconds(300), .seconds(300), .seconds(300)] })
        #expect(client.fetchCount == 5)
        store.stopBackgroundPolling()
    }

    @Test func aRateLimitWaitsOutTheLadderStepWithoutCountingTowardsAFault() async {
        let client = FailableTaskClient(source: .github, failure: .rateLimited)
        let store = makeStore([client])
        store.startBackgroundPolling()
        for step in 1...6 {
            #expect(await eventually { sleeper.durations.count == step })
            sleeper.wake()
        }
        #expect(!supervisor.health(of: .tasks).isFaulted)
        store.stopBackgroundPolling()
    }

    @Test func aSuccessfulPollSleepsTheNormalIntervalAndKeepsTasksRunning() async {
        let client = FailableTaskClient(source: .github, failure: nil)
        let store = makeStore([client])
        store.startBackgroundPolling()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(300)])
        #expect(supervisor.health(of: .tasks) == .running)
        store.stopBackgroundPolling()
    }

    @Test func aCancelledRefreshShowsNoError() async {
        let client = FailableTaskClient(source: .github, failure: .transport(message: "cancelled"))
        let store = makeStore([client])
        let refresh = Task { await store.refresh() }
        refresh.cancel()
        await refresh.value
        #expect(client.fetchCount == 1)
        #expect(store.sourceStates[.github] == .notConfigured)
        #expect(supervisor.health(of: .tasks) == .running)
    }

    @Test func safeModeKeepsPollingFromStarting() async {
        let client = FailableTaskClient(source: .github, failure: nil)
        let store = makeStore([client], supervisor: makeSupervisor(isSafeModeRequested: true))
        store.startBackgroundPolling()
        await settle()
        #expect(client.fetchCount == 0)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func refreshOnAFaultedFeatureResumesItFirst() async {
        let client = FailableTaskClient(source: .github, failure: .unauthorized)
        let store = makeStore([client])
        await store.refresh()
        #expect(supervisor.health(of: .tasks).isFaulted)
        client.succeed()
        await store.refresh()
        #expect(supervisor.health(of: .tasks) == .running)
        #expect(store.sourceStates[.github] == .loaded(count: 0))
    }

    @Test func aViewerOpeningWhileFaultedStartsNothing() async {
        let client = FailableTaskClient(source: .github, failure: .unauthorized)
        let store = makeStore([client])
        await store.refresh()
        store.viewerAppeared()
        await settle()
        #expect(client.fetchCount == 1)
        store.viewerDisappeared()
    }

    @Test func tasksAppearInTheWatchedListFromTheStart() {
        _ = makeStore([])
        #expect(supervisor.supervisedFeatures.contains(.tasks))
    }
}
