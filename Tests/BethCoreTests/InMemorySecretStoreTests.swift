import Testing

@testable import BethCore

struct InMemorySecretStoreTests {
    @Test func savedTokenCanBeRead() throws {
        let store = InMemorySecretStore()
        try store.saveToken("example-token", for: .linear)
        #expect(try store.readToken(for: .linear) == "example-token")
        #expect(try store.readToken(for: .slack) == nil)
        #expect(store.hasToken(for: .linear))
    }

    @Test func savingOverwritesTheOldToken() throws {
        let store = InMemorySecretStore()
        try store.saveToken("first", for: .slack)
        try store.saveToken("second", for: .slack)
        #expect(try store.readToken(for: .slack) == "second")
    }

    @Test func deletedTokenIsGone() throws {
        let store = InMemorySecretStore()
        try store.saveToken("example-token", for: .gitlab)
        try store.deleteToken(for: .gitlab)
        #expect(try store.readToken(for: .gitlab) == nil)
        #expect(!store.hasToken(for: .gitlab))
    }

    @Test func emptyTokenIsRejected() {
        let store = InMemorySecretStore()
        #expect(throws: SecretStoreError.emptyToken) {
            try store.saveToken("", for: .tmetric)
        }
    }
}
