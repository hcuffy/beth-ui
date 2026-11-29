import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class FakePresenter: McpWebAuthPresenting {
    private let seen = Mutex<[URL]>([])
    private let answer: @Sendable (URL) throws -> URL

    init(answer: @escaping @Sendable (URL) throws -> URL) {
        self.answer = answer
    }

    var urls: [URL] { seen.withLock { $0 } }

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        seen.withLock { $0.append(url) }
        return try answer(url)
    }

    static var approving: FakePresenter {
        FakePresenter { url in
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let state = items.first { $0.name == "state" }?.value ?? ""
            return McpAuthFixtures.url("beth://oauth/callback?code=code-1&state=\(state)")
        }
    }
}

struct McpOAuthFlowTests {
    private typealias Fixtures = McpAuthFixtures

    private let accountId = UUID()
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func http() -> FakeAuthHttp {
        FakeAuthHttp { request in
            switch request.url?.absoluteString {
            case "https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(Fixtures.resourceMetadata)
            case "https://auth.example.com/.well-known/oauth-authorization-server": Fixtures.json(Fixtures.serverMetadata())
            case "https://auth.example.com/register": Fixtures.json(#"{"client_id":"client-1"}"#, status: 201)
            case "https://auth.example.com/token": Fixtures.json(Fixtures.tokenBody)
            default: nil
            }
        }
    }

    private func flow(_ http: FakeAuthHttp, presenter: FakePresenter, store: McpOAuthRecordStore) -> McpOAuthFlow {
        let reference = now
        return McpOAuthFlow(http: http, presenter: presenter, store: store, now: { reference })
    }

    private var request: McpOAuthLoginRequest { McpOAuthLoginRequest(accountId: accountId, serverUrl: Fixtures.serverUrl) }

    @Test func fullFlowSavesTheRecord() async throws {
        let store = McpOAuthRecordStore(secretStore: InMemorySecretStore())
        let http = http()
        let presenter = FakePresenter.approving
        try await flow(http, presenter: presenter, store: store).login(request)
        let record = try #require(try store.load(for: accountId))
        #expect(record.accessToken == "access-1")
        #expect(record.refreshToken == "refresh-1")
        #expect(record.clientId == "client-1")
        #expect(record.tokenEndpoint == "https://auth.example.com/token")
        #expect(record.issuer == Fixtures.issuer)
        #expect(record.resource == "https://mcp.example.com/mcp")
        #expect(record.expiresAt == now.addingTimeInterval(3600))
        let authorize = try #require(presenter.urls.first)
        #expect(authorize.host == "auth.example.com")
        let tokenRequest = try #require(http.requests.last)
        let body = Fixtures.body(of: tokenRequest)
        #expect(body.contains("code=code-1"))
        let verifier = try #require(body.components(separatedBy: "&").first { $0.hasPrefix("code_verifier=") }?.dropFirst(14))
        let challenge = try #require(
            URLComponents(url: authorize, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "code_challenge" }?.value)
        #expect(McpPkce.challenge(for: String(verifier)) == challenge)
    }

    @Test func aLoginForAnAccountThatIsGoneSavesNothing() async throws {
        let store = McpOAuthRecordStore(secretStore: InMemorySecretStore())
        let gone = McpOAuthLoginRequest(accountId: accountId, serverUrl: Fixtures.serverUrl, isStillWanted: { false })
        await #expect(throws: McpAuthError.cancelled) { try await flow(http(), presenter: FakePresenter.approving, store: store).login(gone) }
        #expect(!store.hasRecord(for: accountId))
    }

    @Test func cancelledLoginSavesNothing() async throws {
        let store = McpOAuthRecordStore(secretStore: InMemorySecretStore())
        let presenter = FakePresenter { _ in throw McpAuthError.cancelled }
        await #expect(throws: McpAuthError.cancelled) { try await flow(http(), presenter: presenter, store: store).login(request) }
        #expect(!store.hasRecord(for: accountId))
    }

    @Test func aWrongStateStopsBeforeTheTokenRequest() async throws {
        let store = McpOAuthRecordStore(secretStore: InMemorySecretStore())
        let http = http()
        let presenter = FakePresenter { _ in McpAuthFixtures.url("beth://oauth/callback?code=code-1&state=forged") }
        await #expect(throws: McpAuthError.stateMismatch) { try await flow(http, presenter: presenter, store: store).login(request) }
        #expect(!http.requestedUrls.contains("https://auth.example.com/token"))
        #expect(!store.hasRecord(for: accountId))
    }

    @Test func serversWithoutRegistrationAreRefused() async throws {
        let store = McpOAuthRecordStore(secretStore: InMemorySecretStore())
        let http = FakeAuthHttp { request in
            let metadata = Fixtures.serverMetadata(issuer: "https://mcp.example.com").replacingOccurrences(
                of: #""registration_endpoint":"https://auth.example.com/register","#, with: "")
            return request.url?.path.contains("oauth-authorization-server") == true ? Fixtures.json(metadata) : nil
        }
        let presenter = FakePresenter.approving
        await #expect(throws: McpAuthError.registrationUnsupported) { try await flow(http, presenter: presenter, store: store).login(request) }
        #expect(presenter.urls.isEmpty)
    }

    @Test func deletingAnAccountRemovesItsRecord() throws {
        let secrets = InMemorySecretStore()
        let store = McpOAuthRecordStore(secretStore: secrets)
        try store.save(Fixtures.record(expiresAt: nil), for: accountId)
        #expect(secrets.accounts == ["custom.\(accountId.uuidString.lowercased()).oauth"])
        try store.delete(for: accountId)
        #expect(secrets.accounts.isEmpty)
    }
}
