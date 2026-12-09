import Foundation
import Testing

@testable import BethCore

private final class RefusingSecretStore: EnumerableSecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var readCount = 0
    let status: Int32

    init(status: Int32) {
        self.status = status
    }

    var reads: Int { lock.withLock { readCount } }

    func accountNames() -> [String] { [] }

    func readSecret(account: String) throws(SecretStoreError) -> String? {
        lock.withLock { readCount += 1 }
        throw .keychain(status: status)
    }

    func saveSecret(_ secret: String, account: String) throws(SecretStoreError) {}

    func deleteSecret(account: String) throws(SecretStoreError) {}
}

struct VaultSecretStoreRefusalTests {
    @Test func refusedPromptIsNotRepeated() {
        let backing = RefusingSecretStore(status: errSecUserCanceled)
        let store = VaultSecretStore(backing: backing)

        #expect(!store.hasSecret(account: "first"))
        #expect(!store.hasSecret(account: "second"))
        #expect(backing.reads == 1)
    }

    @Test func savingAsksAgainAfterARefusal() {
        let backing = RefusingSecretStore(status: errSecUserCanceled)
        let store = VaultSecretStore(backing: backing)
        _ = store.hasSecret(account: "first")

        #expect(throws: SecretStoreError.self) { try store.saveSecret("test-token", account: "first") }
        #expect(backing.reads == 2)
    }

    @Test func otherErrorsAreRetried() {
        let backing = RefusingSecretStore(status: errSecInteractionNotAllowed)
        let store = VaultSecretStore(backing: backing)

        _ = store.hasSecret(account: "first")
        _ = store.hasSecret(account: "first")
        #expect(backing.reads == 2)
    }
}
