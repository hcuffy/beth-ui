import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct TMetricStoreTests {
    private struct Fixture {
        let store: TMetricStore
        let accounts: CustomAccountsStore
        let settings: AppSettings
        let client: RecordingToolClient
        let directory: String
        let suite: String
    }

    private func makeFixture(pollInterval: Duration = .seconds(60), answer: String = "null") throws -> Fixture {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        let suite = "io.github.hcuffy.beth.tests.tmetric-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let settings = AppSettings(userDefaults: defaults)
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets, tester: tester
        ).loaded()
        let client = RecordingToolClient(answer: answer)
        let dependencies = TMetricStoreDependencies(tester: tester, makeClient: { _ in client }, pollInterval: pollInterval)
        let store = TMetricStore(settings: settings, accounts: accounts, dependencies: dependencies)
        return Fixture(store: store, accounts: accounts, settings: settings, client: client, directory: directory, suite: suite)
    }

    private func cleanUp(_ fixture: Fixture) {
        try? FileManager.default.removeItem(atPath: fixture.directory)
        UserDefaults().removePersistentDomain(forName: fixture.suite)
    }

    private func confirm(_ accounts: CustomAccountsStore) throws {
        accounts.confirmCommandLine(for: try #require(accounts.accounts.first))
    }

    private func addServer(to accounts: CustomAccountsStore) throws -> UUID {
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "tmetric"
        draft.command = "node"
        draft.argumentEntries = [CustomDraftEntry(value: "/path/to/server.js")]
        var entry = CustomDraftEntry()
        entry.name = "TMETRIC_API_TOKEN"
        entry.value = "test-token"
        entry.isSecret = true
        draft.environment = [entry]
        try accounts.save(try #require(draft.build()))
        return draft.id
    }

    @Test func startsNotLinkedAndOnlyListsStdioServers() throws {
        let fixture = try makeFixture()
        defer { cleanUp(fixture) }
        #expect(fixture.store.state == .notLinked)
        _ = try addServer(to: fixture.accounts)
        var http = CustomAccountDraft(kind: .mcpHttp)
        http.name = "remote"
        http.url = "https://mcp.example.com"
        try fixture.accounts.save(try #require(http.build()))
        #expect(fixture.store.selectableServers.map(\.name) == ["tmetric"])
    }

    @Test func linkIsPersistedInSettings() throws {
        let fixture = try makeFixture()
        defer { cleanUp(fixture) }
        let id = try addServer(to: fixture.accounts)
        fixture.store.link(serverId: id)
        #expect(fixture.settings.tmetricMcpServerId == id)
        #expect(fixture.store.state == .idle)
        let defaults = try #require(UserDefaults(suiteName: fixture.suite))
        #expect(AppSettings(userDefaults: defaults).tmetricMcpServerId == id)
        fixture.store.link(serverId: nil)
        #expect(fixture.store.state == .notLinked)
    }

    @Test func refreshNeedsConfirmationThenConnectsAndReadsTheTimer() async throws {
        let answer = #"{"running":true,"timer":{"note":"Example task","startTime":"2025-03-01T09:00:00"}}"#
        let fixture = try makeFixture(answer: answer)
        defer { cleanUp(fixture) }
        fixture.store.link(serverId: try addServer(to: fixture.accounts))
        await fixture.store.refreshTimer()
        guard case .needsConfirmation(let line) = fixture.store.state else {
            Issue.record("expected a confirmation")
            return
        }
        #expect(line.hasPrefix("node /path/to/server.js\nEnvironment variables:\nTMETRIC_API_TOKEN="))
        #expect(fixture.client.calls.isEmpty)
        await fixture.store.confirmCommandAndRefresh()
        #expect(fixture.store.state == .connected(toolCount: 3))
        #expect(fixture.store.timer?.taskName == "Example task")
    }

    @Test func testButtonReportsTheResult() async throws {
        let fixture = try makeFixture(answer: #"{"running":false,"timer":null}"#)
        defer { cleanUp(fixture) }
        fixture.store.link(serverId: try addServer(to: fixture.accounts))
        try confirm(fixture.accounts)
        await fixture.store.runTest()
        #expect(
            fixture.store.testResult
                == CustomTestResult(date: fixture.store.testResult?.date ?? Date(), isSuccess: true, summary: "No timer running."))
        #expect(fixture.store.timer == nil)
    }

    @Test func malformedAnswerBecomesAFailure() async throws {
        let fixture = try makeFixture(answer: "garbage")
        defer { cleanUp(fixture) }
        fixture.store.link(serverId: try addServer(to: fixture.accounts))
        try confirm(fixture.accounts)
        await fixture.store.refreshTimer()
        #expect(fixture.store.state == .failed(message: TMetricError.unreadableOutput.message))
    }

    @Test func missingServerIsReported() async throws {
        let fixture = try makeFixture()
        defer { cleanUp(fixture) }
        fixture.settings.tmetricMcpServerId = UUID()
        await fixture.store.refreshTimer()
        #expect(fixture.store.state == .serverMissing)
    }

    @Test func pollingRunsOnlyWhileSomethingIsVisible() async throws {
        let fixture = try makeFixture(pollInterval: .milliseconds(50))
        defer { cleanUp(fixture) }
        fixture.store.link(serverId: try addServer(to: fixture.accounts))
        try confirm(fixture.accounts)
        fixture.store.viewerAppeared()
        fixture.store.viewerAppeared()
        #expect(await waitUntil { fixture.client.calls.count >= 2 })
        fixture.store.viewerDisappeared()
        let whileOneViewerRemains = fixture.client.calls.count
        #expect(await waitUntil { fixture.client.calls.count > whileOneViewerRemains })
        fixture.store.viewerDisappeared()
        try await Task.sleep(for: .milliseconds(100))
        let afterStop = fixture.client.calls.count
        try await Task.sleep(for: .milliseconds(300))
        #expect(fixture.client.calls.count == afterStop)
    }

    private func linkedFixture(answer: String) throws -> Fixture {
        let fixture = try makeFixture(answer: answer)
        fixture.store.link(serverId: try addServer(to: fixture.accounts))
        try confirm(fixture.accounts)
        return fixture
    }

    @Test func startWithoutRunningTimerOnlyStarts() async throws {
        let fixture = try linkedFixture(answer: "null")
        defer { cleanUp(fixture) }
        await fixture.store.startTimer(note: "ABC-1 Example")
        let names = fixture.client.calls.map(\.name)
        #expect(names == ["tmetric_get_active_timer", "tmetric_start_timer", "tmetric_get_active_timer"])
        #expect(fixture.client.calls[1].arguments == ["note": .string("ABC-1 Example")])
    }

    @Test func startWhileRunningStopsTheRunningTimerFirst() async throws {
        let fixture = try linkedFixture(answer: #"{"running":true,"timer":{"note":"Old"}}"#)
        defer { cleanUp(fixture) }
        await fixture.store.startTimer(note: "ABC-2")
        let names = fixture.client.calls.map(\.name)
        #expect(names == ["tmetric_get_active_timer", "tmetric_stop_timer", "tmetric_start_timer", "tmetric_get_active_timer"])
    }

    @Test func stopCallsTheToolWithoutArgumentsAndRefreshes() async throws {
        let fixture = try linkedFixture(answer: "null")
        defer { cleanUp(fixture) }
        await fixture.store.stopTimer()
        #expect(fixture.client.calls.map(\.name) == ["tmetric_stop_timer", "tmetric_get_active_timer"])
        #expect(fixture.client.calls[0].arguments.isEmpty)
        #expect(fixture.store.state == .connected(toolCount: 3))
    }

    @Test func aStartedTimerIsNotReportedAsFailedWhenTheRefreshFails() async throws {
        let fixture = try linkedFixture(answer: "null")
        defer { cleanUp(fixture) }
        fixture.client.answer("garbage", after: TMetricService.startTimerTool)
        #expect(await fixture.store.startTimerOutcome(note: "ABC-1") == .succeeded)
        #expect(fixture.store.state == .failed(message: TMetricError.unreadableOutput.message))
    }

    @Test func aStoppedTimerIsNotReportedAsFailedWhenTheRefreshFails() async throws {
        let fixture = try linkedFixture(answer: "null")
        defer { cleanUp(fixture) }
        fixture.client.answer("garbage", after: TMetricService.stopTimerTool)
        #expect(await fixture.store.stopTimerOutcome() == .succeeded)
        #expect(fixture.store.state == .failed(message: TMetricError.unreadableOutput.message))
    }

    @Test func startWithoutLinkDoesNothing() async throws {
        let fixture = try makeFixture()
        defer { cleanUp(fixture) }
        await fixture.store.startTimer(note: "ABC-1")
        #expect(fixture.client.calls.isEmpty)
        #expect(fixture.store.state == .notLinked)
    }
}
