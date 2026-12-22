import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class CallCounter: Sendable {
    private let value = Mutex(0)

    var count: Int { value.withLock { $0 } }

    func increment() { value.withLock { $0 += 1 } }
}

@Suite(.usesPipes)
struct McpOAuthSessionTests {
    private typealias Fixtures = McpAuthFixtures

    private let accountId = UUID()
    private let resource = McpAuthFixtures.url("https://mcp.example.com/mcp")
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func expired() -> McpOAuthRecord {
        Fixtures.record(expiresAt: now.addingTimeInterval(-10))
    }

    private func make(_ http: FakeAuthHttp) throws -> (McpOAuthTokenProvider, McpOAuthRecordStore, InMemorySecretStore) {
        let secrets = InMemorySecretStore()
        let store = McpOAuthRecordStore(secretStore: secrets)
        try store.save(expired(), for: accountId)
        let reference = now
        return (McpOAuthTokenProvider(store: store, http: http, now: { reference }), store, secrets)
    }

    private func slowHttp(delay: Duration, calls: CallCounter? = nil) -> FakeAuthHttp {
        FakeAuthHttp { _ in
            calls?.increment()
            try? await Task.sleep(for: delay)
            return Fixtures.json(#"{"access_token":"access-new","token_type":"Bearer","expires_in":3600,"refresh_token":"refresh-2"}"#)
        }
    }

    @Test func aRefreshFinishingAfterLogOutDoesNotSaveTheRecordAgain() async throws {
        let (provider, store, secrets) = try make(slowHttp(delay: .milliseconds(300)))
        let source = provider.source(for: accountId, resource: resource)
        let pending = Task { try await source.accessToken() }
        try await Task.sleep(for: .milliseconds(80))
        try await provider.logOut(accountId: accountId)
        _ = try? await pending.value
        try await Task.sleep(for: .milliseconds(400))
        #expect(!store.hasRecord(for: accountId))
        #expect(secrets.accounts.isEmpty)
    }

    @Test func endingTheSessionSynchronouslyBlocksALateSave() async throws {
        let (provider, store, secrets) = try make(slowHttp(delay: .milliseconds(300)))
        let source = provider.source(for: accountId, resource: resource)
        let pending = Task { try await source.accessToken() }
        try await Task.sleep(for: .milliseconds(80))
        try provider.endSession(for: accountId)
        _ = try? await pending.value
        try await Task.sleep(for: .milliseconds(400))
        #expect(!store.hasRecord(for: accountId))
        #expect(secrets.accounts.isEmpty)
    }

    @Test func aRefreshDoesNotOverwriteANewerLogin() async throws {
        let (provider, store, _) = try make(slowHttp(delay: .milliseconds(300)))
        let source = provider.source(for: accountId, resource: resource)
        let pending = Task { try await source.accessToken() }
        try await Task.sleep(for: .milliseconds(80))
        try await provider.logOut(accountId: accountId)
        var newer = Fixtures.record(expiresAt: now.addingTimeInterval(3600), refreshToken: "refresh-newer")
        newer.accessToken = "access-newer"
        try store.save(newer, for: accountId)
        _ = try? await pending.value
        try await Task.sleep(for: .milliseconds(400))
        #expect(try store.load(for: accountId)?.accessToken == "access-newer")
    }

    @Test func aFinishedRefreshDoesNotDropARunningRefreshEntry() async throws {
        let calls = CallCounter()
        let (provider, store, _) = try make(slowHttp(delay: .milliseconds(600), calls: calls))
        let source = provider.source(for: accountId, resource: resource)
        let first = Task { try await source.accessToken() }
        try await Task.sleep(for: .milliseconds(100))
        try await provider.logOut(accountId: accountId)
        try store.save(expired(), for: accountId)
        let second = Task { try await source.accessToken() }
        try await Task.sleep(for: .milliseconds(100))
        _ = try? await first.value
        let third = Task { try await source.accessToken() }
        #expect(try await second.value == "access-new")
        #expect(try await third.value == "access-new")
        #expect(calls.count == 2)
    }

    @Test func storedAccessTokenNeverRefreshes() async throws {
        let http = slowHttp(delay: .zero)
        let (provider, store, _) = try make(http)
        let source = provider.source(for: accountId, resource: resource)
        #expect(await source.storedAccessToken() == nil)
        try store.save(Fixtures.record(expiresAt: now.addingTimeInterval(600)), for: accountId)
        #expect(await source.storedAccessToken() == "access-old")
        let other = provider.source(for: accountId, resource: Fixtures.url("https://other.example.com/mcp"))
        #expect(await other.storedAccessToken() == nil)
        #expect(http.requests.isEmpty)
    }

    @Test func refreshRefusesALocalTokenEndpointForAPublicResource() async throws {
        let http = slowHttp(delay: .zero)
        let (provider, store, _) = try make(http)
        var record = expired()
        record.tokenEndpoint = "https://192.168.1.2/token"
        try store.save(record, for: accountId)
        await #expect(throws: McpAuthError.needsLogin) { try await provider.source(for: accountId, resource: resource).accessToken() }
        #expect(http.requests.isEmpty)
    }

    @Test func refreshKeepsTheLifetimeOfTheNewToken() async throws {
        let (provider, store, _) = try make(slowHttp(delay: .zero))
        _ = try await provider.source(for: accountId, resource: resource).accessToken()
        #expect(try store.load(for: accountId)?.lifetime == 3600)
    }

    @MainActor
    @Test func removingAnAccountEndsTheSessionThroughTheProvider() async throws {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let secrets = InMemorySecretStore()
        let accounts = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets,
            tester: CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        ).loaded()
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = "Remote"
        draft.url = "https://mcp.example.com/mcp"
        let submission = try #require(draft.build())
        try accounts.save(submission)
        let id = submission.account.id
        let store = McpOAuthRecordStore(secretStore: secrets)
        try store.save(expired(), for: id)
        let reference = now
        let provider = McpOAuthTokenProvider(store: store, http: slowHttp(delay: .milliseconds(300)), now: { reference })
        accounts.oauthSessions = provider
        let source = provider.source(for: id, resource: resource)
        let pending = Task { try await source.accessToken() }
        try await Task.sleep(for: .milliseconds(80))
        try accounts.remove(id: id)
        _ = try? await pending.value
        try await Task.sleep(for: .milliseconds(400))
        #expect(!store.hasRecord(for: id))
        #expect(secrets.accounts.isEmpty)
    }
}
