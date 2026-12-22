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
            tester: CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        ).loaded()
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

    private func reopen(_ fixture: Fixture) -> McpDiscoveryStore {
        McpDiscoveryStore(
            accounts: fixture.accounts, dependencies: McpDiscoveryDependencies(homeDirectory: fixture.home, userDefaults: fixture.defaults))
    }

    @Test func firstLaunchOffersWithoutReadingAnyFile() throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        fixture.store.offerFirstLaunchScanIfNeeded()
        #expect(fixture.store.isOfferingScan)
        #expect(fixture.store.servers.isEmpty)
        #expect(fixture.store.bannerCount == 0)
    }

    @Test func acceptingTheOfferScansAndShowsABannerOnce() async throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        fixture.store.offerFirstLaunchScanIfNeeded()
        await fixture.store.acceptScanOffer()
        #expect(!fixture.store.isOfferingScan)
        #expect(fixture.store.bannerCount == 2)
        let reopened = reopen(fixture)
        #expect(reopened.bannerCount == 2)
        reopened.dismissBanner()
        #expect(reopened.bannerCount == 0)
        let again = reopen(fixture)
        #expect(again.bannerCount == 0)
        again.offerFirstLaunchScanIfNeeded()
        #expect(!again.isOfferingScan)
        #expect(again.servers.isEmpty)
    }

    @Test func decliningTheOfferIsRememberedAndScansNothing() async throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        fixture.store.offerFirstLaunchScanIfNeeded()
        fixture.store.declineScanOffer()
        #expect(!fixture.store.isOfferingScan)
        #expect(fixture.store.servers.isEmpty)
        let reopened = reopen(fixture)
        reopened.offerFirstLaunchScanIfNeeded()
        #expect(!reopened.isOfferingScan)
        await reopened.scan()
        #expect(reopened.servers.count == 2)
    }

    @Test func existingUsersWhoCompletedTheOldScanAreNotAsked() throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        fixture.defaults.set(true, forKey: McpDiscoveryStore.scannedKey)
        fixture.store.offerFirstLaunchScanIfNeeded()
        #expect(!fixture.store.isOfferingScan)
    }

    @Test func firstLaunchOfferIsSkippedWhenMcpServersExist() throws {
        let fixture = try makeFixture(files: [".claude.json": claudeFile])
        defer { cleanUp(fixture) }
        var existing = CustomAccountDraft(kind: .mcpStdio)
        existing.name = "mine"
        existing.command = "node"
        try fixture.accounts.save(try #require(existing.build()))
        fixture.store.offerFirstLaunchScanIfNeeded()
        #expect(!fixture.store.isOfferingScan)
        #expect(fixture.store.bannerCount == 0)
        #expect(fixture.store.servers.isEmpty)
        #expect(fixture.defaults.bool(forKey: McpDiscoveryStore.scannedKey))
    }

    @Test func acceptingWithNothingFoundShowsNoBanner() async throws {
        let fixture = try makeFixture(files: [:])
        defer { cleanUp(fixture) }
        fixture.store.offerFirstLaunchScanIfNeeded()
        await fixture.store.acceptScanOffer()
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
