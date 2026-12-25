import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct TMetricBackgroundPollingTests {
    private final class Readings {
        var values: [TMetricTimerReading] = []
    }

    private func makeStore(answer: String, directory: String, suite: String) throws -> (TMetricStore, RecordingToolClient) {
        let defaults = try #require(UserDefaults(suiteName: suite))
        let settings = AppSettings(userDefaults: defaults)
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets, tester: tester
        ).loaded()
        let client = RecordingToolClient(answer: answer)
        let store = TMetricStore(
            settings: settings, accounts: accounts,
            dependencies: TMetricStoreDependencies(tester: tester, makeClient: { _ in client }, pollInterval: .milliseconds(15)))
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "tmetric"
        draft.command = "node"
        draft.argumentEntries = [CustomDraftEntry(value: "/path/to/server.js")]
        try accounts.save(try #require(draft.build()))
        store.link(serverId: draft.id)
        accounts.confirmCommandLine(for: try #require(accounts.accounts.first))
        return (store, client)
    }

    private func withStore(
        answer: String = #"{"running":true,"timer":{"note":"Example task","startTime":"2025-03-01T09:00:00"}}"#,
        _ body: (TMetricStore, RecordingToolClient) async throws -> Void
    ) async throws {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        let suite = "io.github.hcuffy.beth.tests.tmetric-bg-\(UUID().uuidString)"
        defer {
            try? FileManager.default.removeItem(atPath: directory)
            UserDefaults().removePersistentDomain(forName: suite)
        }
        let (store, client) = try makeStore(answer: answer, directory: directory, suite: suite)
        try await body(store, client)
    }

    @Test func backgroundPollingRunsWithoutAnyViewerAndStops() async throws {
        try await withStore { store, client in
            store.startBackgroundPolling()
            #expect(await waitUntil { client.calls.count >= 3 })
            store.stopBackgroundPolling()
            try await Task.sleep(for: .milliseconds(80))
            let stopped = client.calls.count
            try await Task.sleep(for: .milliseconds(100))
            #expect(client.calls.count == stopped)
        }
    }

    @Test func backgroundPollingSurvivesTheLastViewerLeaving() async throws {
        try await withStore { store, client in
            store.startBackgroundPolling()
            store.viewerAppeared()
            store.viewerDisappeared()
            let before = client.calls.count
            #expect(await waitUntil { client.calls.count >= before + 3 })
            store.stopBackgroundPolling()
        }
    }

    @Test func stoppingBackgroundPollingKeepsAViewersPolling() async throws {
        try await withStore { store, client in
            store.viewerAppeared()
            store.startBackgroundPolling()
            store.stopBackgroundPolling()
            let before = client.calls.count
            #expect(await waitUntil { client.calls.count >= before + 3 })
            store.viewerDisappeared()
        }
    }

    @Test func everyRefreshReportsTheTimerReading() async throws {
        try await withStore { store, _ in
            let readings = Readings()
            store.onTimerReading = { readings.values.append($0) }
            await store.refreshTimer()
            guard case .running(let timer)? = readings.values.last else {
                Issue.record("Expected a running reading")
                return
            }
            #expect(timer.taskName == "Example task")
        }
        try await withStore(answer: #"{"running":false,"timer":null}"#) { store, _ in
            let readings = Readings()
            store.onTimerReading = { readings.values.append($0) }
            await store.refreshTimer()
            #expect(readings.values == [.stopped])
        }
        try await withStore(answer: "garbage") { store, _ in
            let readings = Readings()
            store.onTimerReading = { readings.values.append($0) }
            await store.refreshTimer()
            #expect(readings.values == [.unavailable(TMetricError.unreadableOutput.message)])
        }
    }

    @Test func aNotLinkedStoreReportsAnUnavailableReading() async throws {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        let suite = "io.github.hcuffy.beth.tests.tmetric-bg-\(UUID().uuidString)"
        defer {
            try? FileManager.default.removeItem(atPath: directory)
            UserDefaults().removePersistentDomain(forName: suite)
        }
        let (store, _) = try makeStore(answer: "null", directory: directory, suite: suite)
        store.link(serverId: nil)
        let readings = Readings()
        store.onTimerReading = { readings.values.append($0) }
        await store.refreshTimer()
        #expect(readings.values == [.unavailable("TMetric is not linked")])
    }
}
