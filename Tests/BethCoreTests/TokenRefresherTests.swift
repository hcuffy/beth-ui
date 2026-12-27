import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class SwitchableTaskClient: TaskClient, Sendable {
    let source = TaskSource.github
    let isValid = Mutex(false)

    func currentAccount() async throws(TaskClientError) -> TaskAccount {
        TaskAccount(login: "test-user", displayName: "Test User")
    }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        try await fetchAssigned().items
    }

    func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult {
        guard isValid.withLock({ $0 }) else { throw .unauthorized }
        return TaskFetchResult(items: [])
    }
}

private final class HeldTaskClient: TaskClient, Sendable {
    let source = TaskSource.github
    let fetches = Mutex(0)
    let gate = AsyncStream.makeStream(of: Void.self)

    func currentAccount() async throws(TaskClientError) -> TaskAccount {
        TaskAccount(login: "test-user", displayName: "Test User")
    }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        []
    }

    func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult {
        let number = fetches.withLock { count in
            count += 1
            return count
        }
        if number == 1 { _ = await gate.stream.first { _ in true } }
        return TaskFetchResult(items: [])
    }
}

@MainActor
@Suite struct TokenRefresherTests {
    private func makeRefresher(tasks: TasksStore) -> TokenRefresher {
        let settings = AppSettings(userDefaults: UserDefaults(suiteName: "TokenRefresherTests-\(UUID().uuidString)") ?? .standard)
        return TokenRefresher(
            targets: TokenRefreshTargets(
                tasks: tasks, slack: SlackStore(dependencies: SlackStoreDependencies(makeClient: { nil })),
                focus: FocusStore(settings: settings, dependencies: FocusStoreDependencies(makeClient: { nil })),
                vacation: VacationStore(settings: settings, dependencies: VacationStoreDependencies(makeClient: { nil }))))
    }

    @Test func correctedTokenResumesTheFaultedSectionAndReportsTheResult() async {
        let client = SwitchableTaskClient()
        let tasks = TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .github ? client : nil }))
        let refresher = makeRefresher(tasks: tasks)
        await refresher.tokenChanged(for: .github)
        #expect(refresher.status(for: .github) == .failed(message: TaskClientError.unauthorized.message))
        #expect(tasks.supervisor.health(of: .tasks).isFaulted)
        client.isValid.withLock { $0 = true }
        await refresher.tokenChanged(for: .github)
        #expect(refresher.status(for: .github) == .connected)
        #expect(!tasks.supervisor.health(of: .tasks).isFaulted)
    }

    @Test func aRefreshAlreadyInFlightIsRunAgainWithTheNewToken() async {
        let client = HeldTaskClient()
        let tasks = TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .github ? client : nil }))
        let refresher = makeRefresher(tasks: tasks)
        let earlier = Task { await tasks.refresh() }
        while client.fetches.withLock({ $0 }) == 0 { await Task.yield() }
        let saved = Task { await refresher.tokenChanged(for: .github) }
        while refresher.status(for: .github) != .checking || tasks.refreshWaiters.isEmpty { await Task.yield() }
        client.gate.continuation.yield()
        await earlier.value
        await saved.value
        #expect(client.fetches.withLock { $0 } == 2)
        #expect(refresher.status(for: .github) == .connected)
    }

    @Test func removedOrUnconfiguredTokensHaveNoStatus() async {
        let tasks = TasksStore(dependencies: TasksStoreDependencies(makeClient: { _ in nil }))
        let refresher = makeRefresher(tasks: tasks)
        await refresher.tokenChanged(for: .gitlab)
        await refresher.tokenChanged(for: .slack)
        #expect(refresher.status(for: .gitlab) == nil)
        #expect(refresher.status(for: .slack) == nil)
        #expect(refresher.status(for: .tmetric) == nil)
    }

    @Test func pausedSectionIsReportedAsPaused() async {
        let tasks = TasksStore(dependencies: TasksStoreDependencies(makeClient: { _ in nil }))
        let refresher = makeRefresher(tasks: tasks)
        tasks.supervisor.pause(.tasks, reason: .safeMode)
        await refresher.tokenChanged(for: .linear)
        #expect(refresher.status(for: .linear) == .paused)
    }

    @Test func keychainAccountsMapBackToTheirIntegration() {
        for integration in Integration.allCases {
            #expect(Integration(keychainAccount: integration.keychainAccount) == integration)
        }
        #expect(Integration(keychainAccount: "custom.example") == nil)
    }
}
