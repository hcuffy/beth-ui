import BethCore
import Foundation
import Testing

struct VaultSecretStoreTests {
    @Test func migratesLegacyItemsIntoOneVaultItem() throws {
        let backing = InMemorySecretStore()
        try backing.saveSecret("test-token-a", account: "integration.linear")
        try backing.saveSecret("test-token-b", account: "integration.slack")
        let vault = VaultSecretStore(backing: backing)
        #expect(try vault.readSecret(account: "integration.linear") == "test-token-a")
        #expect(backing.accounts == [VaultSecretStore.vaultAccount])
        #expect(try vault.readSecret(account: "integration.slack") == "test-token-b")
    }

    @Test func savesAndDeletesInsideTheVault() throws {
        let backing = InMemorySecretStore()
        let vault = VaultSecretStore(backing: backing)
        try vault.saveSecret("test-token", account: "integration.github")
        #expect(backing.accounts == [VaultSecretStore.vaultAccount])
        #expect(vault.hasSecret(account: "integration.github"))
        let reloaded = VaultSecretStore(backing: backing)
        #expect(try reloaded.readSecret(account: "integration.github") == "test-token")
        try reloaded.deleteSecret(account: "integration.github")
        #expect(!reloaded.hasSecret(account: "integration.github"))
        #expect(backing.accounts.isEmpty)
    }

    @Test func legacyItemAddedLaterMovesIntoTheVault() throws {
        let backing = InMemorySecretStore()
        let vault = VaultSecretStore(backing: backing)
        try vault.saveSecret("test-token", account: "integration.github")
        try backing.saveSecret("test-token-late", account: "custom.example")
        #expect(try vault.readSecret(account: "custom.example") == "test-token-late")
        #expect(backing.accounts == [VaultSecretStore.vaultAccount])
    }

    @Test func emptySecretIsRejected() {
        let vault = VaultSecretStore(backing: InMemorySecretStore())
        #expect(throws: SecretStoreError.emptyToken) { try vault.saveSecret("", account: "integration.github") }
    }
}

final class CountingSecretStore: EnumerableSecretStore, @unchecked Sendable {
    let inner = InMemorySecretStore()
    var deniedAccounts: Set<String> = []
    private(set) var readCount: [String: Int] = [:]

    func accountNames() -> [String] { inner.accountNames() }

    func readSecret(account: String) throws(SecretStoreError) -> String? {
        readCount[account, default: 0] += 1
        if deniedAccounts.contains(account) { throw .keychain(status: -128) }
        return try inner.readSecret(account: account)
    }

    func saveSecret(_ secret: String, account: String) throws(SecretStoreError) { try inner.saveSecret(secret, account: account) }
    func deleteSecret(account: String) throws(SecretStoreError) { try inner.deleteSecret(account: account) }
}

struct VaultSecretStoreDeniedTests {
    @Test func deniedLegacyItemIsAskedForOnlyOnce() throws {
        let backing = CountingSecretStore()
        try backing.inner.saveSecret("test-token", account: "integration.linear")
        backing.deniedAccounts = ["integration.linear"]
        let vault = VaultSecretStore(backing: backing)
        for _ in 0..<5 { _ = try vault.readSecret(account: "integration.linear") }
        #expect(backing.readCount["integration.linear"] == 1)
    }
}
