import Foundation

public enum SecretStoreError: Error, Equatable, Sendable {
    case emptyToken
    case encodingFailed
    case unexpectedData
    case keychain(status: Int32)
}

public protocol SecretStore: Sendable {
    func readSecret(account: String) throws(SecretStoreError) -> String?
    func saveSecret(_ secret: String, account: String) throws(SecretStoreError)
    func deleteSecret(account: String) throws(SecretStoreError)
    func hasSecret(account: String) -> Bool
}

public protocol EnumerableSecretStore: SecretStore {
    func accountNames() -> [String]
}

extension SecretStore {
    public func hasSecret(account: String) -> Bool {
        guard let secret = try? readSecret(account: account) else { return false }
        return !secret.isEmpty
    }

    public func readToken(for integration: Integration) throws(SecretStoreError) -> String? {
        try readSecret(account: integration.keychainAccount)
    }

    public func saveToken(_ token: String, for integration: Integration) throws(SecretStoreError) {
        try saveSecret(token, account: integration.keychainAccount)
    }

    public func deleteToken(for integration: Integration) throws(SecretStoreError) {
        try deleteSecret(account: integration.keychainAccount)
    }

    public func hasToken(for integration: Integration) -> Bool {
        hasSecret(account: integration.keychainAccount)
    }
}

public final class InMemorySecretStore: EnumerableSecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var secrets: [String: String] = [:]

    public init() {}

    public var accounts: Set<String> {
        lock.withLock { Set(secrets.keys) }
    }

    public func accountNames() -> [String] {
        lock.withLock { Array(secrets.keys) }
    }

    public func readSecret(account: String) throws(SecretStoreError) -> String? {
        lock.withLock { secrets[account] }
    }

    public func saveSecret(_ secret: String, account: String) throws(SecretStoreError) {
        guard !secret.isEmpty else {
            throw .emptyToken
        }
        lock.withLock { secrets[account] = secret }
    }

    public func deleteSecret(account: String) throws(SecretStoreError) {
        _ = lock.withLock { secrets.removeValue(forKey: account) }
    }
}
