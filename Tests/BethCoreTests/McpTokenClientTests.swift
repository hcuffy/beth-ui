import Foundation
import Testing

@testable import BethCore

struct McpTokenClientTests {
    private typealias Fixtures = McpAuthFixtures

    private let reference = Date(timeIntervalSince1970: 1_000_000)

    private func grant(_ kind: McpTokenGrant.Kind, secret: String? = nil) -> McpTokenGrant {
        McpTokenGrant(
            kind: kind, endpoint: McpAuthFixtures.url("https://auth.example.com/token"), clientId: "client-1", clientSecret: secret,
            resource: "https://mcp.example.com/mcp")
    }

    private func client(_ response: McpAuthResponse) -> (McpTokenClient, FakeAuthHttp) {
        let http = FakeAuthHttp { _ in response }
        return (McpTokenClient(http: http, now: { Date(timeIntervalSince1970: 1_000_000) }), http)
    }

    @Test func codeExchangeSendsAFormAndParsesTheAnswer() async throws {
        let (tokens, http) = client(Fixtures.json(Fixtures.tokenBody))
        let response = try await tokens.request(grant(.authorizationCode(code: "code 1", verifier: "verifier-1")))
        #expect(response.accessToken == "access-1")
        #expect(response.refreshToken == "refresh-1")
        #expect(response.expiresAt == reference.addingTimeInterval(3600))
        #expect(response.scope == "read")
        let request = try #require(http.requests.first)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        let body = Fixtures.body(of: request)
        for part in [
            "grant_type=authorization_code", "code=code%201", "code_verifier=verifier-1", "redirect_uri=beth%3A%2F%2Foauth%2Fcallback",
            "resource=https%3A%2F%2Fmcp.example.com%2Fmcp", "client_id=client-1",
        ] { #expect(body.contains(part)) }
        #expect(!body.contains("client_secret"))
    }

    @Test func refreshSendsTheRefreshTokenAndResource() async throws {
        let (tokens, http) = client(Fixtures.json(#"{"access_token":"a","token_type":"bearer"}"#))
        let response = try await tokens.request(grant(.refresh(token: "refresh-1"), secret: "test-secret"))
        #expect(response.expiresAt == nil)
        #expect(response.refreshToken == nil)
        let body = Fixtures.body(of: try #require(http.requests.first))
        #expect(body.contains("grant_type=refresh_token"))
        #expect(body.contains("refresh_token=refresh-1"))
        #expect(body.contains("resource="))
        #expect(body.contains("client_secret=test-secret"))
    }

    @Test func rejectsOtherTokenTypesAndMissingTokens() async {
        let mac = client(Fixtures.json(#"{"access_token":"a","token_type":"mac"}"#)).0
        await #expect(throws: McpAuthError.unsupportedTokenType) { try await mac.request(grant(.refresh(token: "r"))) }
        let empty = client(Fixtures.json(#"{"token_type":"Bearer"}"#)).0
        await #expect(throws: McpAuthError.tokenRequestFailed("the answer has no access token")) {
            try await empty.request(grant(.refresh(token: "r")))
        }
    }

    @Test func errorsNeverEchoTheRequest() async {
        let invalid = client(Fixtures.json(#"{"error":"invalid_grant"}"#, status: 400)).0
        await #expect(throws: McpAuthError.invalidGrant) { try await invalid.request(grant(.refresh(token: "refresh-secret"))) }
        let other = client(Fixtures.json(#"{"error":"invalid_client","error_description":"Unknown\nclient"}"#, status: 401)).0
        await #expect(throws: McpAuthError.tokenRequestFailed("HTTP 401 Unauthorized, invalid_client: Unknown client")) {
            try await other.request(grant(.refresh(token: "refresh-secret")))
        }
    }
}
