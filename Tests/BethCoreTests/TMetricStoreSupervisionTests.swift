import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class FailingToolClient: McpToolClient, Sendable {
    private let failure: Mutex<(any Error)?>
    private let connects = Mutex(0)
    private let rejectsStart = Mutex(false)

    init(failure: (any Error)?) {
        self.failure = Mutex(failure)
    }

    var connectCount: Int { connects.withLock { $0 } }

    func succeed() { failure.withLock { $0 = nil } }

    func rejectStarts() { rejectsStart.withLock { $0 = true } }

    func connect() async throws -> McpServerSummary {
        connects.withLock { $0 += 1 }
        if let error = failure.withLock({ $0 }) { throw error }
        return McpServerSummary(serverName: "fake", serverVersion: "1", toolCount: 1, toolNames: [])
    }

    func listTools() async throws -> [McpToolDescriptor] { [] }

    func call(_ call: McpToolCall) async throws -> McpToolResult {
        guard rejectsStart.withLock({ $0 }) else { return McpToolResult(text: #"{"running":false}"#) }
        if call.name == TMetricService.startTimerTool { throw McpTestError.closed }
        return McpToolResult(text: #"{"running":true,"timer":{"note":"Example task","startTime":"2025-03-01T09:00:00"}}"#)
    }

    func shutdown() async {}
}

@Suite(.usesPipes)
@MainActor
struct TMetricStoreSupervisionTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func withStore(
        failure: (any Error)?, supervisor: FeatureSupervisor? = nil, _ body: (TMetricStore, FailingToolClient) async throws -> Void
    ) async throws {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        let suite = "io.github.hcuffy.beth.tests.tmetric-supervision-\(UUID().uuidString)"
        defer {
            try? FileManager.default.removeItem(atPath: directory)
            UserDefaults().removePersistentDomain(forName: suite)
        }
        let settings = AppSettings(userDefaults: try #require(UserDefaults(suiteName: suite)))
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets, tester: tester
        ).loaded()
        let client = FailingToolClient(failure: failure)
        var dependencies = TMetricStoreDependencies(tester: tester, makeClient: { _ in client })
        dependencies.supervisor = supervisor ?? self.supervisor
        let sleeper = sleeper
        dependencies.sleep = { try await sleeper.sleep($0) }
        let store = TMetricStore(settings: settings, accounts: accounts, dependencies: dependencies)
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "tmetric"
        draft.command = "node"
        draft.argumentEntries = [CustomDraftEntry(value: "/path/to/server.js")]
        try accounts.save(try #require(draft.build()))
        store.link(serverId: draft.id)
        accounts.confirmCommandLine(for: try #require(accounts.accounts.first))
        try await body(store, client)
    }

    @Test func aServerThatCannotLaunchFaultsTMetricAtOnce() async throws {
        try await withStore(failure: McpTestError.launchFailed("no such file")) { store, client in
            await store.refreshTimer()
            #expect(supervisor.health(of: .tmetric).isFaulted)
            #expect(supervisor.health(of: .tmetric).faultReport?.message == "Could not start the server: no such file")
            #expect(client.connectCount == 1)
        }
    }

    @Test func aDroppedConnectionRetriesOnTheLadder() async throws {
        try await withStore(failure: McpTestError.closed) { store, client in
            store.startBackgroundPolling()
            for step in 1...4 {
                #expect(await eventually { sleeper.durations.count == step })
                sleeper.wake()
            }
            #expect(await eventually { supervisor.health(of: .tmetric).isFaulted })
            #expect(await eventually { sleeper.durations == [.seconds(30), .seconds(120), .seconds(300), .seconds(300), .seconds(300)] })
            #expect(client.connectCount == 5)
            store.stopBackgroundPolling()
        }
    }

    @Test func aWorkingServerSleepsTheNormalInterval() async throws {
        try await withStore(failure: nil) { store, _ in
            store.startBackgroundPolling()
            #expect(await eventually { sleeper.durations.count == 1 })
            #expect(sleeper.durations == [.seconds(60)])
            #expect(supervisor.health(of: .tmetric) == .running)
            store.stopBackgroundPolling()
        }
    }

    @Test func aManualRefreshOnAFaultedTMetricResumesItFirst() async throws {
        try await withStore(failure: McpTestError.launchFailed("no such file")) { store, client in
            await store.refreshTimer()
            #expect(supervisor.health(of: .tmetric).isFaulted)
            client.succeed()
            await store.refreshTimer()
            #expect(supervisor.health(of: .tmetric) == .running)
            #expect(client.connectCount == 2)
        }
    }

    @Test func aCancelledPollDoesNotStayOnConnecting() async throws {
        try await withStore(failure: CancellationError()) { store, _ in
            await store.refreshTimer()
            #expect(store.state == .idle)
        }
    }

    @Test func wakingRestartsOnlyARunningPoll() async throws {
        try await withStore(failure: nil) { store, client in
            store.handleWake()
            await settle()
            #expect(client.connectCount == 0)
            store.startBackgroundPolling()
            #expect(await eventually { sleeper.durations.count == 1 })
            store.handleWake()
            #expect(await eventually { client.connectCount == 2 })
            store.stopBackgroundPolling()
        }
    }

    @Test func wakingLeavesAFaultedPollStopped() async throws {
        try await withStore(failure: McpTestError.launchFailed("no such file")) { store, client in
            store.startBackgroundPolling()
            #expect(await eventually { supervisor.health(of: .tmetric).isFaulted })
            store.handleWake()
            await settle()
            #expect(client.connectCount == 1)
            store.stopBackgroundPolling()
        }
    }

    @Test func aSwitchThatCannotStartTheNewTimerShowsNoRunningTimer() async throws {
        try await withStore(failure: nil) { store, client in
            client.rejectStarts()
            await store.refreshTimer()
            #expect(store.timer != nil)
            await store.startTimer(note: "Next task")
            #expect(store.timer == nil)
            #expect(store.state == .failed(message: McpTestError.closed.message))
        }
    }

    @Test func safeModeKeepsPollingFromStarting() async throws {
        try await withStore(failure: nil, supervisor: makeSupervisor(isSafeModeRequested: true)) { store, client in
            store.startBackgroundPolling()
            await settle()
            #expect(client.connectCount == 0)
            #expect(sleeper.durations.isEmpty)
        }
    }
}
