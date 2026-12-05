import Foundation
import Testing

@testable import BethCore

struct McpAuthRequestTests {
    private typealias Fixtures = McpAuthFixtures

    private func info(registration: String? = "https://auth.example.com/register") -> McpAuthServerInfo {
        McpAuthServerInfo(
            resource: "https://mcp.example.com/mcp", issuer: Fixtures.issuer,
            authorizationEndpoint: McpAuthFixtures.url("https://auth.example.com/authorize"),
            tokenEndpoint: McpAuthFixtures.url("https://auth.example.com/token"),
            registrationEndpoint: registration.flatMap { URL(string: $0) }, scope: "read")
    }

    @Test func pkceMatchesTheRfc7636Vector() {
        #expect(McpPkce.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func generatedValuesAreUrlSafeAndUnique() throws {
        let first = try McpPkce.generate()
        let second = try McpPkce.generate()
        #expect(first.verifier.count == 43)
        #expect(first.verifier != second.verifier)
        #expect(first.challenge == McpPkce.challenge(for: first.verifier))
        #expect(!first.verifier.contains { "+/=".contains($0) })
        #expect(try McpAuthorizationRequest.makeState().count >= 22)
    }

    @Test func registrationSendsTheDynamicClientBody() async throws {
        let http = FakeAuthHttp { _ in Fixtures.json(#"{"client_id":"client-1"}"#, status: 201) }
        let client = try await McpClientRegistration(http: http).register(with: info())
        #expect(client == McpRegisteredClient(clientId: "client-1", clientSecret: nil))
        let request = try #require(http.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
        #expect(body["client_name"] as? String == "Beth")
        #expect(body["redirect_uris"] as? [String] == ["beth://oauth/callback"])
        #expect(body["grant_types"] as? [String] == ["authorization_code", "refresh_token"])
        #expect(body["response_types"] as? [String] == ["code"])
        #expect(body["token_endpoint_auth_method"] as? String == "none")
    }

    @Test func registrationKeepsAClientSecret() async throws {
        let http = FakeAuthHttp { _ in Fixtures.json(#"{"client_id":"client-1","client_secret":"test-secret"}"#) }
        #expect(try await McpClientRegistration(http: http).register(with: info()).clientSecret == "test-secret")
    }

    @Test func registrationFailuresAreTyped() async {
        let missing = FakeAuthHttp { _ in Fixtures.json("{}") }
        await #expect(throws: McpAuthError.registrationUnsupported) {
            try await McpClientRegistration(http: missing).register(with: info(registration: nil))
        }
        await #expect(throws: McpAuthError.registrationFailed("the answer has no client ID")) {
            try await McpClientRegistration(http: missing).register(with: info())
        }
        let refused = FakeAuthHttp { _ in Fixtures.json("{}", status: 400) }
        await #expect(throws: McpAuthError.registrationFailed("HTTP 400 Bad Request")) {
            try await McpClientRegistration(http: refused).register(with: info())
        }
    }

    private func authorization(scope: String? = "read write") -> McpAuthorizationRequest {
        McpAuthorizationRequest(
            endpoint: McpAuthFixtures.url("https://auth.example.com/authorize"), clientId: "client-1",
            pkce: McpPkce(verifier: "verifier", challenge: "challenge"), state: "state-1", resource: "https://mcp.example.com/mcp", scope: scope)
    }

    @Test func authorizeUrlCarriesAllParameters() throws {
        let components = try #require(URLComponents(url: authorization().url, resolvingAgainstBaseURL: false))
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(components.host == "auth.example.com")
        #expect(items["response_type"] == "code")
        #expect(items["client_id"] == "client-1")
        #expect(items["redirect_uri"] == "beth://oauth/callback")
        #expect(items["code_challenge"] == "challenge")
        #expect(items["code_challenge_method"] == "S256")
        #expect(items["state"] == "state-1")
        #expect(items["resource"] == "https://mcp.example.com/mcp")
        #expect(items["scope"] == "read write")
        #expect(items["code_verifier"] == nil)
        #expect(!authorization().url.absoluteString.contains("verifier"))
        #expect(
            URLComponents(url: authorization(scope: nil).url, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "scope" } == false)
    }

    private func callback(_ text: String, state: String = "state-1") -> Result<String, McpAuthError> {
        Result { () throws(McpAuthError) -> String in
            try McpAuthorizationRequest.code(fromCallback: Fixtures.url(text), expectedState: state)
        }.mapError { $0 }
    }

    @Test func callbackReturnsTheCode() {
        #expect(callback("beth://oauth/callback?code=abc&state=state-1") == .success("abc"))
    }

    @Test func callbackRejectsBadStateSchemeAndMissingCode() {
        #expect(callback("beth://oauth/callback?code=abc&state=other") == .failure(.stateMismatch))
        #expect(callback("beth://oauth/callback?code=abc") == .failure(.stateMismatch))
        #expect(callback("other://oauth/callback?code=abc&state=state-1") == .failure(.invalidCallback("unexpected address")))
        #expect(callback("beth://oauth/elsewhere?code=abc&state=state-1") == .failure(.invalidCallback("unexpected address")))
        #expect(callback("beth://oauth/callback?state=state-1") == .failure(.invalidCallback("no code")))
    }

    @Test func callbackErrorsAreSanitizedAndShort() {
        let long = String(repeating: "x", count: 500)
        let result = callback("beth://oauth/callback?error=access_denied&error_description=\(long)&state=state-1")
        guard case .failure(.authorizationDenied(let message)) = result else {
            Issue.record("expected authorizationDenied")
            return
        }
        #expect(message.count == 200)
        #expect(callback("beth://oauth/callback?error=access_denied&state=state-1") == .failure(.authorizationDenied("access_denied")))
        let multiline = callback("beth://oauth/callback?error=e&error_description=a%0Ab%0D%0Ac&state=state-1")
        #expect(multiline == .failure(.authorizationDenied("a b  c")) || multiline == .failure(.authorizationDenied("a b c")))
        #expect(callback("beth://oauth/callback?error=e&state=wrong") == .failure(.stateMismatch))
    }

    @Test func constantTimeCompareHandlesLengthDifferences() {
        #expect(McpAuthorizationRequest.constantTimeEquals("abc", "abc"))
        #expect(!McpAuthorizationRequest.constantTimeEquals("abc", "abd"))
        #expect(!McpAuthorizationRequest.constantTimeEquals("abc", "abcd"))
    }
}
