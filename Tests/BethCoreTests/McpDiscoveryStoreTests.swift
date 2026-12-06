import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct McpDiscoveryStoreTests {
    private struct Fixture {
        let store: McpDiscoveryStore
        let accounts: CustomAccountsStore
        let secrets: InMemorySecretStore
        let defaults: UserDefaults
        let home: String
        let suite: String
    }

    private func makeFixture(files: [String: String]) throws -> Fixture {
        let home = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        for (relative, text) in files {
            let path = home + "/" + relative
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try text.write(toFile: path, atomically: true, encoding: .utf8)
        }
        let suite = "io.github.hcuffy.beth.tests.discovery-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let secrets = InMemorySecretStore()
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: home + "/support")), secretStore: secrets,
            tester: CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester()))
        let store = McpDiscoveryStore(accounts: accounts, dependencies: McpDiscoveryDependencies(homeDirectory: home, userDefaults: defaults))
        return Fixture(store: store, accounts: accounts, secrets: secrets, defaults: defaults, home: home, suite: suite)
    }

    private func cleanUp(_ fixture: Fixture) {
        try? FileManager.default.removeItem(atPath: fixture.home)
        UserDefaults().removePersistentDomain(forName: fixture.suite)
    }

    private let claudeFile = """
        {"mcpServers":{"tmetric":{"command":"node","args":["/path/to/tmetric.js"],"env":{"TMETRIC_API_TOKEN":"test-token","MODE":"fast"}},
                       "other":{"command":"npx","args":["other"]}}}
        """

    @Test func importSplitsSecretsAndSkipsAlreadyAddedOnRescan() async throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        await fixture.store.scan()
        #expect(fixture.store.servers.count == 2)
        fixture.store.selection = Set(fixture.store.servers.map(\.id))
        let report = fixture.store.importSelected()
        #expect(report.imported.count == 2)
        #expect(report.failures.isEmpty)
        #expect(fixture.accounts.mcpServers.count == 2)
        #expect(fixture.secrets.accounts.count == 1)
        let stored = String(decoding: try JSONEncoder().encode(fixture.accounts.accounts), as: UTF8.self)
        #expect(!stored.contains("test-token"))
        let link = report.imported.first { McpKnownIntegrations.integration(for: $0.server) == .tmetric }
        #expect(link?.accountName == "tmetric")
        await fixture.store.scan(hidingAdded: true)
        #expect(fixture.store.visibleServers.isEmpty)
    }

    @Test func importedNamesThatClashGetASuffix() async throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        var existing = CustomAccountDraft(kind: .mcpStdio)
        existing.name = "other"
        existing.command = "something-else"
        try fixture.accounts.save(try #require(existing.build()))
        await fixture.store.scan()
        fixture.store.selection = Set(fixture.store.servers.filter { $0.name == "other" }.map(\.id))
        let report = fixture.store.importSelected()
        #expect(report.imported.first?.accountName == "other (Claude · default)")
    }

    @Test func firstLaunchScanShowsABannerOnce() async throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        await fixture.store.runFirstLaunchScanIfNeeded()
        #expect(fixture.store.bannerCount == 2)
        let reopened = McpDiscoveryStore(
            accounts: fixture.accounts, dependencies: McpDiscoveryDependencies(homeDirectory: fixture.home, userDefaults: fixture.defaults))
        #expect(reopened.bannerCount == 2)
        reopened.dismissBanner()
        #expect(reopened.bannerCount == 0)
        let again = McpDiscoveryStore(
            accounts: fixture.accounts, dependencies: McpDiscoveryDependencies(homeDirectory: fixture.home, userDefaults: fixture.defaults))
        #expect(again.bannerCount == 0)
        await again.runFirstLaunchScanIfNeeded()
        #expect(again.servers.isEmpty)
    }

    @Test func firstLaunchScanIsSkippedWhenMcpServersExist() async throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        var existing = CustomAccountDraft(kind: .mcpStdio)
        existing.name = "mine"
        existing.command = "node"
        try fixture.accounts.save(try #require(existing.build()))
        await fixture.store.runFirstLaunchScanIfNeeded()
        #expect(fixture.store.bannerCount == 0)
        #expect(fixture.store.servers.isEmpty)
        #expect(fixture.defaults.bool(forKey: McpDiscoveryStore.scannedKey))
    }

    @Test func firstLaunchScanWithNothingFoundShowsNoBanner() async throws {
        let fixture = try makeFixture(files: [:])
        defer { cleanUp(fixture) }
        await fixture.store.runFirstLaunchScanIfNeeded()
        #expect(fixture.store.bannerCount == 0)
    }

    @Test func groupsFollowSourcesAndPutTheFocusedIntegrationFirst() async throws {
        let fixture = try makeFixture(files: [
            ".cursor/mcp.json": #"{"mcpServers":{"plain":{"command":"npx"},"my-tmetric":{"command":"node","args":["t.js"]}}}"#,
            ".claude.json": claudeFile,
        ])
        defer { cleanUp(fixture) }
        await fixture.store.scan()
        #expect(fixture.store.groups(prioritizing: nil).map(\.label) == ["Claude · default", "Cursor"])
        let focused = fixture.store.groups(prioritizing: .tmetric)
        #expect(focused.map(\.servers.first?.name) == ["tmetric", "my-tmetric"])
        fixture.store.selectAll()
        #expect(fixture.store.selection.count == 4)
    }
}
