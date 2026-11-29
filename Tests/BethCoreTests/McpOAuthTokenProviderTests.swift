import Foundation
import Synchronization
import Testing

@testable import BethCore

struct McpOAuthTokenProviderTests {
    private typealias Fixtures = McpAuthFixtures

    private let accountId = UUID()
    private let resource = McpAuthFixtures.url("https://mcp.example.com/mcp")
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func make(_ record: McpOAuthRecord?, http: FakeAuthHttp) throws -> (McpOAuthTokenProvider, McpOAuthRecordStore, any McpAccessTokenSource)
    {
        let store = McpOAuthRecordStore(secretStore: InMemorySecretStore())
        if let record { try store.save(record, for: accountId) }
        let reference = now
        let provider = McpOAuthTokenProvider(store: store, http: http, now: { reference })
        return (provider, store, provider.source(for: accountId, resource: resource))
    }

    private func refreshingHttp(delay: Duration = .zero) -> FakeAuthHttp {
        FakeAuthHttp { _ in
            if delay > .zero { try? await Task.sleep(for: delay) }
            return Fixtures.json(#"{"access_token":"access-new","token_type":"Bearer","expires_in":3600,"refresh_token":"refresh-2"}"#)
        }
    }

    @Test func returnsTheStoredTokenWhileValid() async throws {
        let http = refreshingHttp()
        let (_, _, source) = try make(Fixtures.record(expiresAt: now.addingTimeInterval(600)), http: http)
        #expect(try await source.accessToken() == "access-old")
        #expect(http.requests.isEmpty)
    }

    @Test func returnsNilWithoutALogin() async throws {
        let (provider, _, source) = try make(nil, http: refreshingHttp())
        #expect(try await source.accessToken() == nil)
        #expect(await !provider.isLoggedIn(accountId: accountId))
    }

    @Test func refreshesWhenTheTokenExpiresWithinSixtySeconds() async throws {
        let http = refreshingHttp()
        let (_, store, source) = try make(Fixtures.record(expiresAt: now.addingTimeInterval(59)), http: http)
        #expect(try await source.accessToken() == "access-new")
        let saved = try #require(try store.load(for: accountId))
        #expect(saved.accessToken == "access-new")
        #expect(saved.refreshToken == "refresh-2")
        #expect(saved.expiresAt == now.addingTimeInterval(3600))
        #expect(Fixtures.body(of: try #require(http.requests.first)).contains("refresh_token=refresh-1"))
    }

    @Test func invalidGrantDeletesTheRecordAndNeedsLogin() async throws {
        let http = FakeAuthHttp { _ in Fixtures.json(#"{"error":"invalid_grant"}"#, status: 400) }
        let (_, store, source) = try make(Fixtures.record(expiresAt: now.addingTimeInterval(-5)), http: http)
        await #expect(throws: McpAuthError.needsLogin) { try await source.accessToken() }
        #expect(try store.load(for: accountId) == nil)
    }

    @Test func otherRefreshFailuresKeepTheRecord() async throws {
        let http = FakeAuthHttp { _ in Fixtures.json("{}", status: 500) }
        let (_, store, source) = try make(Fixtures.record(expiresAt: now.addingTimeInterval(-5)), http: http)
        await #expect(throws: McpAuthError.tokenRequestFailed("HTTP 500 Internal Server Error")) { try await source.accessToken() }
        #expect(try store.load(for: accountId) != nil)
    }

    @Test func expiredRecordWithoutRefreshTokenNeedsLogin() async throws {
        let (_, store, source) = try make(Fixtures.record(expiresAt: now.addingTimeInterval(-5), refreshToken: nil), http: refreshingHttp())
        await #expect(throws: McpAuthError.needsLogin) { try await source.accessToken() }
        #expect(try store.load(for: accountId) == nil)
    }

    @Test func concurrentRefreshesShareOneRequest() async throws {
        let http = refreshingHttp(delay: .milliseconds(100))
        let (_, _, source) = try make(Fixtures.record(expiresAt: now.addingTimeInterval(-5)), http: http)
        let tokens = try await withThrowingTaskGroup(of: String?.self) { group in
            for _ in 0..<5 { group.addTask { try await source.accessToken() } }
            return try await group.reduce(into: []) { $0.append($1) }
        }
        #expect(tokens.allSatisfy { $0 == "access-new" })
        #expect(http.requests.count == 1)
    }

    @Test func rejectedTokenRefreshSkipsWorkAlreadyDone() async throws {
        let http = refreshingHttp()
        let (_, _, source) = try make(Fixtures.record(expiresAt: now.addingTimeInterval(600)), http: http)
        #expect(try await source.refreshedAccessToken(rejecting: "access-old") == "access-new")
        #expect(try await source.refreshedAccessToken(rejecting: "access-old") == "access-new")
        #expect(http.requests.count == 1)
    }

    @Test func aRecordForAnotherResourceIsNotUsed() async throws {
        let (provider, _, _) = try make(Fixtures.record(expiresAt: nil), http: refreshingHttp())
        let moved = provider.source(for: accountId, resource: McpAuthFixtures.url("https://other.example.com/mcp"))
        await #expect(throws: McpAuthError.needsLogin) { try await moved.accessToken() }
    }

    @Test func logOutDeletesTheRecord() async throws {
        let (provider, store, _) = try make(Fixtures.record(expiresAt: nil), http: refreshingHttp())
        try await provider.logOut(accountId: accountId)
        #expect(!store.hasRecord(for: accountId))
    }

    @Test func recordsDoNotPrintSecrets() {
        #expect(!"\(Fixtures.record(expiresAt: nil))".contains("access-old"))
        #expect(!"\(Fixtures.record(expiresAt: nil))".contains("refresh-1"))
    }
}
