import Foundation
import Testing

@testable import BethCore

struct McpAuthHardeningTests {
    private typealias Fixtures = McpAuthFixtures

    private func routes(_ table: [String: McpAuthResponse]) -> FakeAuthHttp {
        FakeAuthHttp { request in request.url.flatMap { table[$0.absoluteString] } }
    }

    private func discover(_ http: FakeAuthHttp, server: String = "https://mcp.example.com/mcp") async throws(McpAuthError) -> McpAuthServerInfo {
        try await McpAuthDiscovery(http: http).discover(serverUrl: Fixtures.url(server), challenge: nil)
    }

    @Test(arguments: [
        "localhost", "127.0.0.1", "127.8.8.8", "10.1.2.3", "172.16.0.1", "172.31.255.1", "192.168.1.1", "169.254.169.254", "::1", "[::1]",
        "fc00::1", "fd12::1", "fe80::1", "::ffff:10.0.0.1", "2130706433", "0x7f.0.0.1", "0.0.0.0",
    ])
    func recognisesLocalAddresses(host: String) {
        #expect(McpAuthUrlPolicy.isLocalHost(host))
    }

    @Test(arguments: ["mcp.example.com", "8.8.8.8", "172.32.0.1", "172.15.0.1", "192.169.0.1", "2001:db8::1", "ab.cd"])
    func recognisesPublicAddresses(host: String) {
        #expect(!McpAuthUrlPolicy.isLocalHost(host))
    }

    @Test(arguments: ["https://192.168.1.5", "https://169.254.169.254", "https://[fd00::1]", "https://localhost", "https://10.0.0.1"])
    func aPublicServerCannotPointDiscoveryAtLocalIssuers(issuer: String) async {
        let named = #"{"resource":"https://mcp.example.com/mcp","authorization_servers":["\#(issuer)"]}"#
        let http = routes(["https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(named)])
        await #expect(throws: McpAuthError.insecureUrl("authorization server")) { try await discover(http) }
        #expect(http.requestedUrls.count == 1)
    }

    @Test func aPublicServerCannotUseLocalEndpoints() async {
        for (field, name) in [("token", "token endpoint"), ("authorize", "authorization endpoint"), ("register", "registration endpoint")] {
            let metadata = Fixtures.serverMetadata(issuer: "https://mcp.example.com").replacingOccurrences(
                of: "https://auth.example.com/\(field)", with: "https://192.168.0.9/\(field)")
            let http = routes(["https://mcp.example.com/.well-known/oauth-authorization-server": Fixtures.json(metadata)])
            await #expect(throws: McpAuthError.insecureUrl(name)) { try await discover(http) }
        }
    }

    @Test func aPublicServerCannotUseLocalResourceMetadataFromTheChallenge() async throws {
        let http = routes([:])
        let challenge = McpAuthChallenge(resourceMetadata: URL(string: "https://127.0.0.1/meta"))
        _ = try? await McpAuthDiscovery(http: http).discover(serverUrl: Fixtures.serverUrl, challenge: challenge)
        #expect(!http.requestedUrls.contains("https://127.0.0.1/meta"))
    }

    @Test func aLocalServerMayUseLocalEndpoints() async throws {
        let resource = #"{"resource":"http://localhost:8080/mcp","authorization_servers":["http://localhost:9000"]}"#
        let metadata =
            #"{"issuer":"http://localhost:9000","authorization_endpoint":"http://localhost:9000/a","token_endpoint":"http://localhost:9000/t","registration_endpoint":"http://localhost:9000/r"}"#
        let http = routes([
            "http://localhost:8080/.well-known/oauth-protected-resource/mcp": Fixtures.json(resource),
            "http://localhost:9000/.well-known/oauth-authorization-server": Fixtures.json(metadata),
        ])
        let info = try await discover(http, server: "http://localhost:8080/mcp")
        #expect(info.tokenEndpoint.absoluteString == "http://localhost:9000/t")
    }

    @Test(arguments: [
        #"{"authorization_servers":["https://auth.example.com"]}"#,
        #"{"resource":"https://mcp.example.com","authorization_servers":["https://auth.example.com"]}"#,
        #"{"resource":"https://mcp.example.com/other","authorization_servers":["https://auth.example.com"]}"#,
    ])
    func requiresTheResourceToEqualTheServerUrl(metadata: String) async {
        let http = routes(["https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(metadata)])
        await #expect(throws: McpAuthError.discoveryFailed("the resource metadata does not name this server")) { try await discover(http) }
    }

    @Test func theFallbackPathRequiresTheOriginAsIssuer() async {
        let http = routes([
            "https://mcp.example.com/.well-known/oauth-authorization-server": Fixtures.json(
                Fixtures.serverMetadata(issuer: "https://evil.example.net"))
        ])
        await #expect(throws: McpAuthError.issuerMismatch) { try await discover(http) }
        let missing = routes([
            "https://mcp.example.com/.well-known/oauth-authorization-server": Fixtures.json(#"{"token_endpoint":"https://a.example.com/t"}"#)
        ])
        await #expect(throws: McpAuthError.issuerMismatch) { try await discover(missing) }
    }

    private func tokenResponse(lifetime: String) async throws(McpAuthError) -> McpTokenResponse {
        let body = #"{"access_token":"a","token_type":"Bearer","expires_in":\#(lifetime)}"#
        let reference = Date(timeIntervalSince1970: 1000)
        let grant = McpTokenGrant(
            kind: .refresh(token: "r"), endpoint: Fixtures.url("https://auth.example.com/token"), clientId: "c", clientSecret: nil,
            resource: "https://mcp.example.com/mcp")
        return try await McpTokenClient(http: FakeAuthHttp { _ in Fixtures.json(body) }, now: { reference }).request(grant)
    }

    @Test(arguments: [#""inf""#, #""nan""#, #""Infinity""#, #""-inf""#])
    func rejectsNonFiniteLifetimes(lifetime: String) async {
        await #expect(throws: McpAuthError.tokenRequestFailed("the answer has an invalid lifetime")) { try await tokenResponse(lifetime: lifetime) }
    }

    @Test func clampsLifetimes() async throws {
        #expect(try await tokenResponse(lifetime: "1").lifetime == 30)
        #expect(try await tokenResponse(lifetime: #""0""#).lifetime == 30)
        #expect(try await tokenResponse(lifetime: "-5").lifetime == 30)
        #expect(try await tokenResponse(lifetime: "1e12").lifetime == 365 * 24 * 3600)
        let normal = try await tokenResponse(lifetime: #""3600""#)
        #expect(normal.expiresAt == Date(timeIntervalSince1970: 4600))
    }

    @Test func aShortLifetimeIsUsableRightAfterIssue() async throws {
        let response = try await tokenResponse(lifetime: "30")
        let record = McpOAuthRecord(
            clientId: "c", clientSecret: nil, tokenEndpoint: "https://auth.example.com/token", issuer: nil, accessToken: "a",
            refreshToken: "r", expiresAt: response.expiresAt, resource: "https://mcp.example.com/mcp", lifetime: response.lifetime)
        #expect(record.isUsable(at: Date(timeIntervalSince1970: 1000)))
        #expect(record.isUsable(at: Date(timeIntervalSince1970: 1010)))
        #expect(!record.isUsable(at: Date(timeIntervalSince1970: 1016)))
    }

    @Test func redirectsMustKeepTheHostAndPort() throws {
        func allows(_ from: String, _ to: String) -> Bool { RedirectPolicy.allows(from: Fixtures.url(from), to: Fixtures.url(to)) }
        #expect(allows("https://api.example.com/a", "https://api.example.com/b"))
        #expect(allows("https://api.example.com:443/a", "https://api.example.com/b"))
        #expect(!allows("https://api.example.com/a", "https://api.example.com:8443/b"))
        #expect(!allows("http://localhost:8080/a", "http://localhost:9090/a"))
        #expect(allows("http://localhost:8080/a", "http://localhost:8080/b"))
        #expect(!allows("https://api.example.com/a", "http://api.example.com/b"))
    }

    @Test func secretHoldersDoNotPrintSecrets() throws {
        let grant = McpTokenGrant(
            kind: .authorizationCode(code: "code-secret", verifier: "verifier-secret"), endpoint: Fixtures.url("https://auth.example.com/t"),
            clientId: "c", clientSecret: "client-secret", resource: "r")
        let response = McpTokenResponse(accessToken: "access-secret", refreshToken: "refresh-secret", expiresAt: nil, lifetime: nil, scope: nil)
        let client = McpRegisteredClient(clientId: "c", clientSecret: "client-secret")
        let pkce = McpPkce(verifier: "verifier-secret", challenge: "challenge-value")
        let texts = ["\(grant)", "\(response)", "\(client)", "\(pkce)", String(reflecting: grant), String(reflecting: response)]
        for text in texts + [String(reflecting: client), String(reflecting: pkce), String(describing: Optional(pkce))] {
            #expect(!text.contains("secret"))
            #expect(!text.contains("challenge-value"))
        }
    }
}
