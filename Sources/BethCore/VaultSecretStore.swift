import Foundation

public final class VaultSecretStore: SecretStore, @unchecked Sendable {
    public static let vaultAccount = "beth.vault"
    private static let refusals: [SecretStoreError] = [.keychain(status: errSecUserCanceled), .keychain(status: errSecAuthFailed)]

    private let backing: any EnumerableSecretStore
    private let lock = NSLock()
    private var cache: [String: String]?
    private var refusal: SecretStoreError?
    private var attemptedLegacyAccounts: Set<String> = []

    public init(backing: any EnumerableSecretStore) {
        self.backing = backing
    }

    public func readSecret(account: String) throws(SecretStoreError) -> String? {
        try withVault { vault throws(SecretStoreError) in
            if let secret = vault[account] { return secret }
            guard account != Self.vaultAccount, !attemptedLegacyAccounts.contains(account) else { return nil }
            attemptedLegacyAccounts.insert(account)
            guard let legacy = try? backing.readSecret(account: account), !legacy.isEmpty else { return nil }
            var updated = vault
            updated[account] = legacy
            try persist(updated)
            try? backing.deleteSecret(account: account)
            return legacy
        }
    }

    public func saveSecret(_ secret: String, account: String) throws(SecretStoreError) {
        guard !secret.isEmpty else { throw .emptyToken }
        allowPromptAgain()
        try withVault { vault throws(SecretStoreError) in
            var updated = vault
            updated[account] = secret
            try persist(updated)
            try? backing.deleteSecret(account: account)
        }
    }

    public func deleteSecret(account: String) throws(SecretStoreError) {
        allowPromptAgain()
        try withVault { vault throws(SecretStoreError) in
            var updated = vault
            if updated.removeValue(forKey: account) != nil { try persist(updated) }
            try backing.deleteSecret(account: account)
        }
    }

    public func hasSecret(account: String) -> Bool {
        let inVault = (try? withVault { vault in vault[account]?.isEmpty == false }) ?? false
        return inVault || backing.accountNames().contains(account)
    }

    private func withVault<Result>(_ body: ([String: String]) throws(SecretStoreError) -> Result) throws(SecretStoreError) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body(try loadedVault())
    }

    private func allowPromptAgain() {
        lock.withLock { refusal = nil }
    }

    private func storedVault() throws(SecretStoreError) -> String? {
        if let refusal { throw refusal }
        do {
            return try backing.readSecret(account: Self.vaultAccount)
        } catch {
            if Self.refusals.contains(error) { refusal = error }
            throw error
        }
    }

    private func loadedVault() throws(SecretStoreError) -> [String: String] {
        if let cache { return cache }
        if let stored = try storedVault() {
            guard let data = stored.data(using: .utf8), let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
                throw .unexpectedData
            }
            cache = decoded
            return decoded
        }
        let migrated = migrateLegacyItems()
        if !migrated.isEmpty { try persist(migrated) }
        cache = migrated
        removeMigrated(Set(migrated.keys))
        return migrated
    }

    private func migrateLegacyItems() -> [String: String] {
        var migrated: [String: String] = [:]
        for account in backing.accountNames() where account != Self.vaultAccount {
            attemptedLegacyAccounts.insert(account)
            guard let secret = try? backing.readSecret(account: account), !secret.isEmpty else { continue }
            migrated[account] = secret
        }
        return migrated
    }

    private func removeMigrated(_ accounts: Set<String>) {
        for account in accounts { try? backing.deleteSecret(account: account) }
    }

    private func persist(_ vault: [String: String]) throws(SecretStoreError) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(vault), let text = String(data: data, encoding: .utf8) else { throw .encodingFailed }
        if vault.isEmpty {
            try backing.deleteSecret(account: Self.vaultAccount)
        } else {
            try backing.saveSecret(text, account: Self.vaultAccount)
        }
        cache = vault
    }
}
