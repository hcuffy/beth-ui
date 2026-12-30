import Foundation
import Testing

@testable import BethCore

private struct IssuerPresenter: McpWebAuthPresenting {
    let issuerParameter: String?

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let state = items.first { $0.name == "state" }?.value ?? ""
        var callback = URLComponents(string: "beth://oauth/callback") ?? URLComponents()
        callback.queryItems = [URLQueryItem(name: "code", value: "code-1"), URLQueryItem(name: "state", value: state)]
        if let issuerParameter { callback.queryItems?.append(URLQueryItem(name: "iss", value: issuerParameter)) }
        return callback.url ?? url
    }
}

struct McpOAuthIssuerTests {
    private typealias Fixtures = McpAuthFixtures

    private func login(issuerParameter: String?, advertised: Bool) async throws -> (tokenRequested: Bool, isSaved: Bool) {
        let extra = advertised ? #","authorization_response_iss_parameter_supported":true"# : ""
        let http = FakeAuthHttp { request in
            switch request.url?.absoluteString {
            case "https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(Fixtures.resourceMetadata)
            case "https://auth.example.com/.well-known/oauth-authorization-server": Fixtures.json(Fixtures.serverMetadata(extra: extra))
            case "https://auth.example.com/register": Fixtures.json(#"{"client_id":"client-1"}"#, status: 201)
            case "https://auth.example.com/token": Fixtures.json(Fixtures.tokenBody)
            default: nil
            }
        }
        let store = McpOAuthRecordStore(secretStore: InMemorySecretStore())
        let flow = McpOAuthFlow(http: http, presenter: IssuerPresenter(issuerParameter: issuerParameter), store: store)
        let accountId = UUID()
        do {
            try await flow.login(McpOAuthLoginRequest(accountId: accountId, serverUrl: Fixtures.serverUrl))
        } catch McpAuthError.invalidCallback {
        }
        return (http.requestedUrls.contains("https://auth.example.com/token"), store.hasRecord(for: accountId))
    }

    @Test(arguments: [false, true])
    func anIssuerFromAnotherServerStopsBeforeTheTokenRequest(advertised: Bool) async throws {
        let result = try await login(issuerParameter: "https://other.example.com", advertised: advertised)
        #expect(!result.tokenRequested)
        #expect(!result.isSaved)
    }

    @Test func aMissingIssuerIsRefusedWhenTheServerPromisesOne() async throws {
        let result = try await login(issuerParameter: nil, advertised: true)
        #expect(!result.tokenRequested)
        #expect(!result.isSaved)
    }

    @Test func theMatchingIssuerAndAServerWithoutOneStillLogIn() async throws {
        #expect(try await login(issuerParameter: Fixtures.issuer, advertised: true).isSaved)
        #expect(try await login(issuerParameter: nil, advertised: false).isSaved)
    }
}
