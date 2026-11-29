import Foundation
import Testing

@testable import BethCore

struct LegacyKeychainCleanupTests {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let suite = "io.github.hcuffy.beth.tests.cleanup-\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suite)), suite)
    }

    @Test func removesTheLeftoverTokenOnce() throws {
        let (defaults, suite) = try makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let secrets = InMemorySecretStore()
        try secrets.saveSecret("test-token", account: "integration.notion")
        try secrets.saveSecret("test-token", account: "integration.linear")
        LegacyKeychainCleanup.removeNotionToken(secretStore: secrets, userDefaults: defaults)
        #expect(secrets.accounts == ["integration.linear"])
        try secrets.saveSecret("test-token", account: "integration.notion")
        LegacyKeychainCleanup.removeNotionToken(secretStore: secrets, userDefaults: defaults)
        #expect(secrets.accounts.contains("integration.notion"))
    }

    @Test func integrationListNoLongerContainsNotion() {
        #expect(!Integration.allCases.map(\.rawValue).contains("notion"))
        #expect(Integration.allCases.map(\.rawValue) == ["github", "gitlab", "linear", "slack", "tmetric"])
    }
}
