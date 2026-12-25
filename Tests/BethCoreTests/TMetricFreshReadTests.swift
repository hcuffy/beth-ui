import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class SlowTimerClient: McpToolClient, Sendable {
    private struct State {
        var note = "Old"
        var isHeld = false
        var isBroken = false
        var calls: [String] = []
    }

    private let state = Mutex(State())

    var calls: [String] { state.withLock { $0.calls } }

    func set(note: String) { state.withLock { $0.note = note } }
    func hold() { state.withLock { $0.isHeld = true } }
    func release() { state.withLock { $0.isHeld = false } }
    func breakTool() { state.withLock { $0.isBroken = true } }

    func connect() async throws -> McpServerSummary {
        McpServerSummary(serverName: "fake", serverVersion: "1", toolCount: 3, toolNames: [])
    }

    func listTools() async throws -> [McpToolDescriptor] { [] }

    func call(_ call: McpToolCall) async throws -> McpToolResult {
        McpToolResult(text: try await callTool(call))
    }

    func callTool(_ call: McpToolCall) async throws -> String {
        let (note, isBroken) = state.withLock { state in
            state.calls.append(call.name)
            return (state.note, state.isBroken)
        }
        while state.withLock({ $0.isHeld }) { try await Task.sleep(for: .milliseconds(5)) }
        if call.name == TMetricService.startTimerTool, isBroken { return try broken() }
        return "{\"running\":true,\"timer\":{\"note\":\"\(note)\"}}"
    }

    func shutdown() async {}

    private func broken() throws -> String {
        throw TMetricError.unreadableOutput
    }
}

@Suite(.usesPipes)
@MainActor
struct TMetricFreshReadTests {
    private let client = SlowTimerClient()
    private let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
    private let suite = "io.github.hcuffy.beth.tests.tmetric-fresh-\(UUID().uuidString)"

    private func makeStore() throws -> TMetricStore {
        let settings = AppSettings(userDefaults: try #require(UserDefaults(suiteName: suite)))
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets, tester: tester
        ).loaded()
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "tmetric"
        draft.command = "node"
        try accounts.save(try #require(draft.build()))
        accounts.confirmCommandLine(for: try #require(accounts.accounts.first))
        let client = client
        let store = TMetricStore(
            settings: settings, accounts: accounts,
            dependencies: TMetricStoreDependencies(tester: tester, makeClient: { _ in client }))
        store.link(serverId: draft.id)
        return store
    }

    private func cleanUp() {
        try? FileManager.default.removeItem(atPath: directory)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private func state(of store: TMetricStore) -> VoiceLiveState {
        var state = VoiceLiveState()
        state.hasTMetric = true
        state.timer = store.voiceTimerState
        return state
    }

    @Test func askingWaitsForTheFirstPollAndReadsAgain() async throws {
        defer { cleanUp() }
        let store = try makeStore()
        client.hold()
        store.viewerAppeared()
        defer { store.viewerDisappeared() }
        #expect(await waitUntil { client.calls.count == 1 })
        let read = Task { await store.readTimerFresh() }
        try await Task.sleep(for: .milliseconds(30))
        #expect(store.voiceTimerState == .unknown)
        client.release()
        #expect(await read.value)
        #expect(client.calls.count == 2)
        #expect(store.voiceTimerState == .running(TMetricTimer(taskName: "Old")))
    }

    @Test func aTimerChangedDuringAPollRefusesTheStop() async throws {
        defer { cleanUp() }
        let store = try makeStore()
        #expect(await store.readTimerFresh())
        let asked = state(of: store)
        client.hold()
        let poll = Task { await store.refreshTimer() }
        #expect(await waitUntil { client.calls.count == 2 })
        client.set(note: "New")
        let read = Task { await store.readTimerFresh() }
        try await Task.sleep(for: .milliseconds(30))
        client.release()
        #expect(await read.value)
        await poll.value
        let refusal = VoiceActionPlanner.refusal(for: .stopTimer, askedIn: asked, current: state(of: store))
        #expect(refusal == "The timer changed. Say the command again.")
        #expect(!client.calls.contains(TMetricService.stopTimerTool))
    }

    @Test func aReadThatCannotRunIsNotFresh() async throws {
        defer { cleanUp() }
        let store = try makeStore()
        #expect(await store.readTimerFresh())
        store.link(serverId: nil)
        #expect(await !store.readTimerFresh())
    }

    @Test func aSwitchThatOnlyStopsSaysSo() async throws {
        defer { cleanUp() }
        let store = try makeStore()
        client.breakTool()
        #expect(await store.switchTimer(note: "Next") == .stoppedOnly)
        #expect(TMetricStartResult.stoppedOnly.notice.contains("old timer stopped"))
    }
}
