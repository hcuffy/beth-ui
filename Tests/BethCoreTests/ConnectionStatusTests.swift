import Foundation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct ConnectionStatusTests {
    private func makeSettings() throws -> AppSettings {
        let name = "beth.tests.connection.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        return AppSettings(userDefaults: userDefaults)
    }

    private func probes(_ serverIds: [UUID] = [], calendar: Bool = false) -> ConnectionProbes {
        ConnectionProbes(mcpServerIds: { serverIds }, calendarAccessGranted: { calendar })
    }

    @Test func calendarNeedsRemindersAndAccess() throws {
        let settings = try makeSettings()
        let granted = Mutex(false)
        let status = ConnectionStatus(
            sources: ConnectionSources(
                secretStore: InMemorySecretStore(), settings: settings,
                probes: ConnectionProbes(mcpServerIds: { [] }, calendarAccessGranted: { granted.withLock { $0 } }))
        ).loaded()
        settings.calendarRemindersEnabled = true
        #expect(!status.services.hasCalendar)
        granted.withLock { $0 = true }
        #expect(status.services.hasCalendar)
        settings.calendarRemindersEnabled = false
        #expect(!status.services.hasCalendar)
    }

    @Test func nothingSetUpMeansNothingConnected() throws {
        let status = ConnectionStatus(sources: ConnectionSources(secretStore: InMemorySecretStore(), settings: try makeSettings(), probes: probes()))
            .loaded()
        #expect(status.services == .none)
    }

    @Test func insightsAreConnectedOnlyWhenEnabled() throws {
        let settings = try makeSettings()
        let status = ConnectionStatus(sources: ConnectionSources(secretStore: InMemorySecretStore(), settings: settings, probes: probes())).loaded()
        #expect(!status.services.isInsightsEnabled)
        settings.insights.isEnabled = true
        #expect(status.services.isInsightsEnabled)
        settings.insights.isEnabled = false
        #expect(status.services == .none)
    }

    @Test func backgroundTokenReadsStayOffTheMainThread() async throws {
        let secrets = ThreadRecordingSecretStore()
        try secrets.saveSecret("test-token", account: Integration.gitlab.keychainAccount)
        let status = ConnectionStatus(sources: ConnectionSources(secretStore: secrets, settings: try makeSettings(), probes: probes()))
        await status.refreshTokensInBackground()
        #expect(status.services.hasTaskSource)
        #expect(!secrets.readOnMainThread)
    }

    @Test func aSlowBackgroundReadDoesNotOverwriteANewerOne() async throws {
        let secrets = StaleBackgroundSecretStore()
        let status = ConnectionStatus(sources: ConnectionSources(secretStore: secrets, settings: try makeSettings(), probes: probes()))
        let slow = Task { await status.refreshTokensInBackground() }
        #expect(await eventually { secrets.isReading })
        try secrets.saveSecret("test-token", account: Integration.gitlab.keychainAccount)
        status.refreshTokens()
        secrets.release()
        await slow.value
        #expect(status.services.hasTaskSource)
    }

    @Test func anyTaskTokenConnectsTasks() throws {
        let secrets = InMemorySecretStore()
        try secrets.saveToken("test-token", for: .gitlab)
        let status = ConnectionStatus(sources: ConnectionSources(secretStore: secrets, settings: try makeSettings(), probes: probes())).loaded()
        #expect(status.services.hasTaskSource)
        #expect(!status.services.hasSlack)
    }

    @Test func slackCalendarAndMcpAreDetected() throws {
        let secrets = InMemorySecretStore()
        try secrets.saveToken("test-token", for: .slack)
        let settings = try makeSettings()
        settings.calendarRemindersEnabled = true
        let status = ConnectionStatus(sources: ConnectionSources(secretStore: secrets, settings: settings, probes: probes([UUID()], calendar: true)))
            .loaded()
        #expect(status.services.hasSlack)
        #expect(status.services.hasCalendar)
        #expect(status.services.hasMcpServers)
        #expect(!status.services.hasTMetric)
    }

    @Test func tmetricNeedsItsLinkedServerToExist() throws {
        let settings = try makeSettings()
        let serverId = UUID()
        settings.tmetricMcpServerId = serverId
        let serverIds = Mutex<[UUID]>([])
        let status = ConnectionStatus(
            sources: ConnectionSources(
                secretStore: InMemorySecretStore(), settings: settings,
                probes: ConnectionProbes(mcpServerIds: { serverIds.withLock { $0 } }, calendarAccessGranted: { false }))
        ).loaded()
        #expect(!status.services.hasTMetric)
        serverIds.withLock { $0 = [serverId] }
        #expect(status.services.hasTMetric)
    }

    @Test func removedTokenDisconnectsOnRefresh() throws {
        let secrets = InMemorySecretStore()
        try secrets.saveToken("test-token", for: .github)
        let status = ConnectionStatus(sources: ConnectionSources(secretStore: secrets, settings: try makeSettings(), probes: probes())).loaded()
        #expect(status.services.hasTaskSource)
        try secrets.deleteToken(for: .github)
        status.refreshTokens()
        #expect(!status.services.hasTaskSource)
    }

    @Test func notifyingStoreReportsSavesAndDeletes() throws {
        let base = InMemorySecretStore()
        let counter = ChangeCounter()
        let store = NotifyingSecretStore(base: base) { _ in counter.increment() }
        try store.saveToken("test-token", for: .slack)
        #expect(base.hasToken(for: .slack))
        try store.deleteToken(for: .slack)
        #expect(!store.hasToken(for: .slack))
        #expect(counter.value == 2)
    }
}

private final class ChangeCounter: Sendable {
    private let state = Mutex(0)

    var value: Int { state.withLock { $0 } }

    func increment() {
        state.withLock { $0 += 1 }
    }
}

private final class ThreadRecordingSecretStore: SecretStore {
    private let base = InMemorySecretStore()
    private let onMain = Mutex(false)

    var readOnMainThread: Bool { onMain.withLock { $0 } }

    func readSecret(account: String) throws(SecretStoreError) -> String? {
        if Thread.isMainThread { onMain.withLock { $0 = true } }
        return try base.readSecret(account: account)
    }

    func saveSecret(_ secret: String, account: String) throws(SecretStoreError) {
        try base.saveSecret(secret, account: account)
    }

    func deleteSecret(account: String) throws(SecretStoreError) {
        try base.deleteSecret(account: account)
    }
}

private final class StaleBackgroundSecretStore: SecretStore {
    private let base = InMemorySecretStore()
    private let reading = Mutex(false)
    private let gate = DispatchSemaphore(value: 0)
    private let isReleased = Mutex(false)

    var isReading: Bool { reading.withLock { $0 } }

    func release() {
        isReleased.withLock { $0 = true }
        gate.signal()
    }

    func hasSecret(account: String) -> Bool {
        guard !Thread.isMainThread else { return (try? base.readSecret(account: account)) != nil }
        reading.withLock { $0 = true }
        if !isReleased.withLock({ $0 }) {
            gate.wait()
            gate.signal()
        }
        return false
    }

    func readSecret(account: String) throws(SecretStoreError) -> String? {
        try base.readSecret(account: account)
    }

    func saveSecret(_ secret: String, account: String) throws(SecretStoreError) {
        try base.saveSecret(secret, account: account)
    }

    func deleteSecret(account: String) throws(SecretStoreError) {
        try base.deleteSecret(account: account)
    }
}
