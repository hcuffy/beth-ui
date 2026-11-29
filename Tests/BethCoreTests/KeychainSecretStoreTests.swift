import Foundation
import Security
import Testing

@testable import BethCore

struct KeychainSecretStoreTests {
    private static let isEnabled = ProcessInfo.processInfo.environment["BETH_SKIP_KEYCHAIN_TESTS"] == nil

    @Test(.enabled(if: KeychainSecretStoreTests.isEnabled))
    func roundTripUsesAUniqueServiceAndCleansUp() throws {
        let service = "io.github.hcuffy.beth.tests.\(UUID().uuidString)"
        let store = KeychainSecretStore(service: service)
        let account = "round-trip"
        defer { try? store.deleteSecret(account: account) }
        #expect(try store.readSecret(account: account) == nil)
        #expect(!store.hasSecret(account: account))
        try store.saveSecret("example-one", account: account)
        #expect(store.hasSecret(account: account))
        #expect(try store.readSecret(account: account) == "example-one")
        try store.saveSecret("example-two", account: account)
        #expect(try store.readSecret(account: account) == "example-two")
        try store.deleteSecret(account: account)
        #expect(!store.hasSecret(account: account))
        #expect(try store.readSecret(account: account) == nil)
    }

    @Test(.enabled(if: KeychainSecretStoreTests.isEnabled))
    func itemsAreMarkedThisDeviceOnlyAndOldItemsAreMigratedOnRead() throws {
        let service = "io.github.hcuffy.beth.tests.\(UUID().uuidString)"
        let store = KeychainSecretStore(service: service)
        let account = "accessibility"
        defer { try? store.deleteSecret(account: account) }
        let legacy: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account,
            kSecValueData as String: Data("example".utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        #expect(SecItemAdd(legacy as CFDictionary, nil) == errSecSuccess)
        #expect(try store.readSecret(account: account) == "example")
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account,
            kSecReturnAttributes as String: true, kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        #expect(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        if let accessible = (result as? [String: Any])?[kSecAttrAccessible as String] as? String {
            #expect(accessible == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        }
    }
}
