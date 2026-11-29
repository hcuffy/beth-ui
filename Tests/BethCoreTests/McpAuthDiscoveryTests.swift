import Foundation
import Testing

@testable import BethCore

struct McpAuthDiscoveryTests {
    private typealias Fixtures = McpAuthFixtures

    private func routes(_ table: [String: McpAuthResponse]) -> FakeAuthHttp {
        FakeAuthHttp { request in request.url.flatMap { table[$0.absoluteString] } }
    }

    private func discover(_ http: FakeAuthHttp, challenge: McpAuthChallenge? = nil) async throws(McpAuthError) -> McpAuthServerInfo {
        try await McpAuthDiscovery(http: http).discover(serverUrl: Fixtures.serverUrl, challenge: challenge)
    }

    @Test func usesResourceMetadataFromTheHeader() async throws {
        let http = routes([
            "https://mcp.example.com/custom-meta": Fixtures.json(Fixtures.resourceMetadata),
            "https://auth.example.com/.well-known/oauth-authorization-server": Fixtures.json(Fixtures.serverMetadata()),
        ])
        let challenge = McpAuthChallenge(resourceMetadata: URL(string: "https://mcp.example.com/custom-meta"), scope: "admin")
        let info = try await discover(http, challenge: challenge)
        #expect(info.resource == "https://mcp.example.com/mcp")
        #expect(info.issuer == Fixtures.issuer)
        #expect(info.authorizationEndpoint.absoluteString == "https://auth.example.com/authorize")
        #expect(info.tokenEndpoint.absoluteString == "https://auth.example.com/token")
        #expect(info.registrationEndpoint?.absoluteString == "https://auth.example.com/register")
        #expect(info.scope == "admin")
        #expect(info.authorizationHost == "auth.example.com")
    }

    @Test func fallsBackToTheWellKnownPathThenTheRoot() async throws {
        let pathForm = routes([
            "https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(Fixtures.resourceMetadata),
            "https://auth.example.com/.well-known/oauth-authorization-server": Fixtures.json(Fixtures.serverMetadata()),
        ])
        let first = try await discover(pathForm)
        #expect(first.scope == "read write")
        let rootForm = routes([
            "https://mcp.example.com/.well-known/oauth-protected-resource": Fixtures.json(Fixtures.resourceMetadata),
            "https://auth.example.com/.well-known/oauth-authorization-server": Fixtures.json(Fixtures.serverMetadata()),
        ])
        _ = try await discover(rootForm)
        #expect(rootForm.requestedUrls.first == "https://mcp.example.com/.well-known/oauth-protected-resource/mcp")
    }

    @Test func usesTheServerOriginWhenNoResourceMetadataExists() async throws {
        let http = routes([
            "https://mcp.example.com/.well-known/openid-configuration": Fixtures.json(Fixtures.serverMetadata(issuer: "https://mcp.example.com"))
        ])
        let info = try await discover(http)
        #expect(info.authorizationHost == "auth.example.com")
        #expect(http.requestedUrls.contains("https://mcp.example.com/.well-known/oauth-authorization-server"))
    }

    @Test func triesOpenIdFormsForIssuersWithAPath() async throws {
        let metadata = Fixtures.serverMetadata(issuer: "https://auth.example.com/tenant")
        let resource =
            #"{"resource":"https://mcp.example.com/mcp","authorization_servers":["https://auth.example.com/tenant"]}"#
        let http = routes([
            "https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(resource),
            "https://auth.example.com/tenant/.well-known/openid-configuration": Fixtures.json(metadata),
        ])
        _ = try await discover(http)
        #expect(http.requestedUrls.contains("https://auth.example.com/.well-known/oauth-authorization-server/tenant"))
        #expect(http.requestedUrls.contains("https://auth.example.com/.well-known/openid-configuration/tenant"))
    }

    @Test func refusesAnIssuerMismatch() async {
        let http = routes([
            "https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(Fixtures.resourceMetadata),
            "https://auth.example.com/.well-known/oauth-authorization-server": Fixtures.json(
                Fixtures.serverMetadata(issuer: "https://other.example.com")),
        ])
        await #expect(throws: McpAuthError.issuerMismatch) { try await discover(http) }
    }

    @Test func refusesServersWithoutS256() async {
        let metadata = Fixtures.serverMetadata(issuer: "https://mcp.example.com").replacingOccurrences(of: #"["S256"]"#, with: #"["plain"]"#)
        let http = routes(["https://mcp.example.com/.well-known/oauth-authorization-server": Fixtures.json(metadata)])
        await #expect(throws: McpAuthError.pkceUnsupported) { try await discover(http) }
    }

    @Test func refusesInsecureEndpoints() async {
        let metadata = Fixtures.serverMetadata(issuer: "https://mcp.example.com").replacingOccurrences(
            of: "https://auth.example.com/token", with: "http://auth.example.com/token")
        let http = routes(["https://mcp.example.com/.well-known/oauth-authorization-server": Fixtures.json(metadata)])
        await #expect(throws: McpAuthError.insecureUrl("token endpoint")) { try await discover(http) }
        let named = #"{"resource":"https://mcp.example.com/mcp","authorization_servers":["http://auth.example.com"]}"#
        let insecureIssuer = routes(["https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(named)])
        await #expect(throws: McpAuthError.insecureUrl("authorization server")) { try await discover(insecureIssuer) }
        await #expect(throws: McpAuthError.insecureUrl("server")) {
            try await McpAuthDiscovery(http: insecureIssuer).discover(serverUrl: McpAuthFixtures.url("http://mcp.example.com/mcp"), challenge: nil)
        }
    }

    @Test func refusesResourceMetadataOfAnotherHost() async {
        let other = #"{"resource":"https://elsewhere.example.com/mcp","authorization_servers":["https://auth.example.com"]}"#
        let http = routes(["https://mcp.example.com/.well-known/oauth-protected-resource/mcp": Fixtures.json(other)])
        await #expect(throws: McpAuthError.discoveryFailed("the resource metadata does not name this server")) { try await discover(http) }
    }

    @Test func refusesOversizedMetadata() async {
        let http = FakeAuthHttp { _ in nil }
        let oversized = FakeAuthHttpOversize()
        await #expect(throws: McpAuthError.responseTooLarge) {
            try await McpAuthDiscovery(http: oversized).discover(serverUrl: Fixtures.serverUrl, challenge: nil)
        }
        await #expect(throws: McpAuthError.discoveryFailed("no authorization server metadata was found")) { try await discover(http) }
    }

    @Test func canonicalResourceDropsFragmentQueryAndRootSlash() {
        #expect(McpAuthDiscovery.canonicalResource(McpAuthFixtures.url("HTTPS://MCP.Example.com/")) == "https://mcp.example.com")
        #expect(McpAuthDiscovery.canonicalResource(McpAuthFixtures.url("https://mcp.example.com/mcp?x=1#f")) == "https://mcp.example.com/mcp")
    }
}

struct FakeAuthHttpOversize: McpAuthHttp {
    func send(_ request: URLRequest) async throws(McpAuthError) -> McpAuthResponse { throw .responseTooLarge }
}
