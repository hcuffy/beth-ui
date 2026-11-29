import Foundation
import Testing

@testable import BethCore

struct CustomAccountSecretImportTests {
    private let source = DiscoverySource(label: "Test", scope: .user, path: "/path/to/config.json")
    private let tokenShaped = "ghp_" + String(repeating: "a1B2", count: 9)

    private func submission(arguments: [String] = [], environment: [DiscoveredValue] = []) throws -> CustomAccountSubmission {
        let transport = DiscoveredTransport.stdio(command: "node", arguments: arguments, environment: environment)
        let server = DiscoveredMcpServer(name: "alpha", transport: transport, sources: [source])
        return try #require(server.makeSubmission(id: UUID(), name: "alpha"))
    }

    private func encoded(_ submission: CustomAccountSubmission) throws -> String {
        String(decoding: try JSONEncoder().encode(submission.account), as: UTF8.self)
    }

    @Test func separateApiKeyFlagValueGoesToTheKeychain() throws {
        let result = try submission(arguments: ["server.js", "--api-key", "xyz"])
        #expect(Array(result.secrets.values) == ["xyz"])
        #expect(!(try encoded(result)).contains("xyz"))
        guard case .mcp(let config) = result.account.kind, case .stdio(_, let arguments, _) = config.transport else {
            Issue.record("expected stdio")
            return
        }
        #expect(arguments[0] == .plain("server.js"))
        #expect(arguments[1] == .plain("--api-key"))
        guard case .secret = arguments[2] else {
            Issue.record("expected secret argument")
            return
        }
    }

    @Test func tokenEqualsArgumentGoesToTheKeychain() throws {
        let result = try submission(arguments: ["--token=abc123"])
        #expect(Array(result.secrets.values) == ["--token=abc123"])
        #expect(!(try encoded(result)).contains("abc123"))
    }

    @Test func tokenShapedBareArgumentGoesToTheKeychain() throws {
        let result = try submission(arguments: [tokenShaped])
        #expect(Array(result.secrets.values) == [tokenShaped])
        #expect(!(try encoded(result)).contains(tokenShaped))
    }

    @Test func cookieAndDatabaseUrlEnvironmentValuesGoToTheKeychain() throws {
        let result = try submission(environment: [
            DiscoveredValue(name: "COOKIE", value: "session=example"),
            DiscoveredValue(name: "DATABASE_URL", value: "postgres://user:example-pass@localhost/db"),
            DiscoveredValue(name: "MODE", value: "fast"),
        ])
        #expect(result.secrets.count == 2)
        let text = try encoded(result)
        #expect(!text.contains("session=example"))
        #expect(!text.contains("example-pass"))
        #expect(text.contains("fast"))
    }

    @Test func apiKeyHeaderGoesToTheKeychain() throws {
        let transport = DiscoveredTransport.http(url: "https://mcp.example.com", headers: [DiscoveredValue(name: "X-Api-Key", value: "abc")])
        let server = DiscoveredMcpServer(name: "remote", transport: transport, sources: [source])
        let result = try #require(server.makeSubmission(id: UUID(), name: "remote"))
        #expect(Array(result.secrets.values) == ["abc"])
        #expect(!(try encoded(result)).contains("\"abc\""))
    }

    @Test func previewMasksSecretArguments() {
        let transport = DiscoveredTransport.stdio(command: "node", arguments: ["server.js", "--api-key", "xyz", tokenShaped], environment: [])
        #expect(!transport.summaryLine.contains("xyz"))
        #expect(!transport.summaryLine.contains(tokenShaped))
        #expect(transport.summaryLine.contains("server.js"))
        #expect(transport.summaryLine.contains(McpSecretClassifier.maskedPreview))
    }

    @Test func importedServerWithSecretArgumentIsMarkedAlreadyAdded() throws {
        let transport = DiscoveredTransport.stdio(command: "node", arguments: ["--api-key", "xyz"], environment: [])
        let server = DiscoveredMcpServer(name: "alpha", transport: transport, sources: [source])
        let imported = try #require(server.makeSubmission(id: UUID(), name: "alpha"))
        let marked = McpDiscovery.markAlreadyAdded([server], existing: [imported.account])
        #expect(marked[0].isAlreadyAdded)
    }
}
