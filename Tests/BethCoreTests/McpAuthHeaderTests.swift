import Foundation
import Testing

@testable import BethCore

struct McpAuthHeaderTests {
    @Test func parsesQuotedParameters() {
        let challenge = McpAuthHeader.parse(
            #"Bearer realm="mcp", resource_metadata="https://mcp.example.com/.well-known/oauth-protected-resource", scope="read write""#)
        #expect(challenge.resourceMetadata?.absoluteString == "https://mcp.example.com/.well-known/oauth-protected-resource")
        #expect(challenge.scope == "read write")
    }

    @Test func parsesOddCasingAndSpacing() {
        let challenge = McpAuthHeader.parse(#"bEaReR   Resource_Metadata = "https://mcp.example.com/meta" ,SCOPE=read"#)
        #expect(challenge.resourceMetadata?.absoluteString == "https://mcp.example.com/meta")
        #expect(challenge.scope == "read")
    }

    @Test func parsesEscapedQuotesAndCommasInsideValues() {
        let challenge = McpAuthHeader.parse(#"Bearer scope="a, \"b\" c", resource_metadata="https://mcp.example.com/m""#)
        #expect(challenge.scope == #"a, "b" c"#)
        #expect(challenge.resourceMetadata != nil)
    }

    @Test func findsBearerAfterAnotherScheme() {
        let challenge = McpAuthHeader.parse(#"Basic realm="x", Bearer resource_metadata="https://mcp.example.com/m""#)
        #expect(challenge.resourceMetadata?.absoluteString == "https://mcp.example.com/m")
    }

    @Test func ignoresMissingOrNonBearerHeaders() {
        #expect(McpAuthHeader.parse(nil) == McpAuthChallenge())
        #expect(McpAuthHeader.parse(#"Basic realm="x""#) == McpAuthChallenge())
        #expect(McpAuthHeader.parse("Bearerish scope=read") == McpAuthChallenge())
        #expect(McpAuthHeader.parse("Bearer") == McpAuthChallenge())
    }

    @Test func dropsInsecureResourceMetadataUrls() {
        #expect(McpAuthHeader.parse(#"Bearer resource_metadata="http://evil.example.com/m""#).resourceMetadata == nil)
        #expect(McpAuthHeader.parse(#"Bearer resource_metadata="https://user:pass@mcp.example.com/m""#).resourceMetadata == nil)
        #expect(McpAuthHeader.parse(#"Bearer resource_metadata="http://localhost:3000/m""#).resourceMetadata != nil)
    }

    @Test func sanitizesScope() {
        let challenge = McpAuthHeader.parse("Bearer scope=\"a\u{0}\nb\"")
        #expect(challenge.scope?.contains("\n") == false)
        #expect(challenge.scope?.unicodeScalars.contains("\u{0}") == false)
    }
}
