import Foundation
import Testing

@testable import BethCore

struct ConnectorAuthTests {
    @Test func constantTimeCompareMatchesOnlyEqualStrings() {
        #expect(ConnectorAuth.constantTimeEquals("abc", "abc"))
        #expect(!ConnectorAuth.constantTimeEquals("abc", "abd"))
        #expect(!ConnectorAuth.constantTimeEquals("abc", "abcd"))
        #expect(!ConnectorAuth.constantTimeEquals("", "a"))
        #expect(ConnectorAuth.constantTimeEquals("", ""))
    }

    @Test func bearerHeaderIsParsed() {
        #expect(ConnectorAuth.bearerToken(from: "Bearer abc") == "abc")
        #expect(ConnectorAuth.bearerToken(from: "bearer abc") == "abc")
        #expect(ConnectorAuth.bearerToken(from: "Basic abc") == nil)
        #expect(ConnectorAuth.bearerToken(from: "Bearer ") == nil)
        #expect(ConnectorAuth.bearerToken(from: nil) == nil)
    }

    @Test func missingOrWrongTokenIsRefused() {
        #expect(ConnectorAuth.isAuthorized(header: "Bearer secret", expectedToken: "secret"))
        #expect(!ConnectorAuth.isAuthorized(header: nil, expectedToken: "secret"))
        #expect(!ConnectorAuth.isAuthorized(header: "Bearer other", expectedToken: "secret"))
        #expect(!ConnectorAuth.isAuthorized(header: "Bearer secret", expectedToken: nil))
        #expect(!ConnectorAuth.isAuthorized(header: "Bearer ", expectedToken: ""))
    }

    @Test func originRule() {
        let allowed: Set<String> = ["https://beth.example.com"]
        #expect(ConnectorOriginPolicy.isAllowed(nil, allowedOrigins: []))
        #expect(ConnectorOriginPolicy.isAllowed("https://beth.example.com", allowedOrigins: allowed))
        #expect(ConnectorOriginPolicy.isAllowed("HTTPS://Beth.Example.com/", allowedOrigins: allowed))
        #expect(!ConnectorOriginPolicy.isAllowed("https://evil.example.com", allowedOrigins: allowed))
        #expect(!ConnectorOriginPolicy.isAllowed("null", allowedOrigins: allowed))
        #expect(!ConnectorOriginPolicy.isAllowed("https://beth.example.com", allowedOrigins: []))
    }

    @Test func tokensAreRandomBase64UrlAndStoredInTheVault() throws {
        let store = InMemorySecretStore()
        let tokens = ConnectorTokenStore(secretStore: store)
        #expect(tokens.current() == nil)
        let first = try tokens.ensure()
        #expect(first.count == 43)
        #expect(first.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        #expect(try tokens.ensure() == first)
        #expect(try store.readSecret(account: "connector.token") == first)
        let second = try tokens.rotate()
        #expect(second != first)
        #expect(tokens.current() == second)
    }

    @Test func endpointAndOriginFromThePublicUrl() {
        #expect(ConnectorEndpoint.message(for: "") == nil)
        #expect(ConnectorEndpoint.endpoint(for: "") == nil)
        #expect(ConnectorEndpoint.endpoint(for: "https://beth.example.com/") == "https://beth.example.com/mcp")
        #expect(ConnectorEndpoint.endpoint(for: "https://beth.example.com:8443/base") == "https://beth.example.com:8443/base/mcp")
        #expect(ConnectorEndpoint.origin(for: "https://Beth.example.com:8443/base") == "https://beth.example.com:8443")
        #expect(ConnectorEndpoint.message(for: "ftp://beth.example.com") != nil)
        #expect(ConnectorEndpoint.message(for: "not a url") != nil)
        #expect(ConnectorEndpoint.message(for: "https://user:pass@beth.example.com") != nil)
        #expect(ConnectorEndpoint.message(for: "https://beth.example.com/?a=1") != nil)
        #expect(ConnectorEndpoint.endpoint(for: "https://beth.example.com/?a=1") == nil)
    }
}
