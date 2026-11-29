import Foundation
import Testing

@testable import BethCore

struct McpDiscoveryTests {
    private let source = DiscoverySource(label: "Claude · work", scope: .user, path: "/path/to/.claude.json")

    private func parse(_ json: String, includesProjects: Bool = true) -> [DiscoveredMcpServer] {
        McpDiscoveryParser.parse(data: Data(json.utf8), source: source, includesProjects: includesProjects)
    }

    private func write(_ text: String, to path: String) throws {
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    @Test func parsesTopLevelAndProjectServers() {
        let servers = parse(
            """
            {"mcpServers":{"alpha":{"command":"node","args":["/path/to/alpha.js"],"env":{"ALPHA_API_TOKEN":"test-token","MODE":"fast"}}},
             "projects":{"/path/to/project":{"mcpServers":{"beta":{"type":"stdio","command":"npx","args":["-y","beta"]}}},
                         "/path/to/other":{"allowedTools":[]}}}
            """)
        #expect(servers.map(\.name) == ["alpha", "beta"])
        guard case .stdio(let command, let arguments, let environment) = servers[0].transport else {
            Issue.record("expected stdio")
            return
        }
        #expect(command == "node")
        #expect(arguments == ["/path/to/alpha.js"])
        #expect(environment.map(\.name) == ["ALPHA_API_TOKEN", "MODE"])
    }

    @Test func projectServersAreIgnoredForFilesWithoutProjects() {
        let json = #"{"projects":{"/p":{"mcpServers":{"beta":{"command":"npx"}}}}}"#
        #expect(parse(json, includesProjects: false).isEmpty)
    }

    @Test func parsesHttpAndSseServers() {
        let servers = parse(
            """
            {"mcpServers":{"remote":{"type":"http","url":"https://mcp.example.com","headers":{"Authorization":"Bearer test-token"}},
                           "events":{"type":"sse","url":"https://sse.example.com/mcp"},
                           "cursor":{"url":"https://cursor.example.com/mcp"}}}
            """)
        #expect(servers.map(\.name) == ["cursor", "events", "remote"])
        #expect(servers.allSatisfy { $0.transport.badge == "HTTP" })
        #expect(servers[2].transport.values.first?.isSecret == true)
    }

    @Test func unknownShapesAreSkippedWithoutFailing() {
        let servers = parse(
            """
            {"mcpServers":{"bad1":"text","bad2":{"type":"websocket","command":"x"},"bad3":{},"bad4":{"command":""},
                           "bad5":{"type":"http"},"good":{"command":"node","args":[1,"ok",null],"env":{"N":1,"B":{"x":1}}}}}
            """)
        #expect(servers.map(\.name) == ["good"])
        guard case .stdio(_, let arguments, let environment) = servers[0].transport else {
            Issue.record("expected stdio")
            return
        }
        #expect(arguments == ["ok"])
        #expect(environment.map(\.name) == ["N"])
        #expect(parse("not json").isEmpty)
        #expect(parse("[1,2]").isEmpty)
    }

    @Test func secretNamesAreClassifiedAndMasked() {
        for name in ["TMETRIC_API_TOKEN", "api_key", "Client_Secret", "DB_PASSWORD", "Authorization"] {
            #expect(McpSecretClassifier.isSecret(name: name))
        }
        for name in ["MODE", "BASE_URL", "REGION"] { #expect(!McpSecretClassifier.isSecret(name: name)) }
        let secret = DiscoveredValue(name: "API_KEY", value: "test-token")
        #expect(secret.isSecret)
        #expect(secret.preview == McpSecretClassifier.maskedPreview)
        #expect(!secret.preview.contains("test-token"))
        #expect(DiscoveredValue(name: "MODE", value: "fast").preview == "fast")
        #expect(!DiscoveredValue(name: "API_KEY", value: "").isSecret)
    }

    @Test func identicalServersMergeAndListAllSources() {
        let other = DiscoverySource(label: "Cursor", scope: .user, path: "/path/to/mcp.json")
        let first = DiscoveredMcpServer(name: "alpha", transport: .stdio(command: "node", arguments: ["a.js"], environment: []), sources: [source])
        let same = DiscoveredMcpServer(
            name: "alpha", transport: .stdio(command: "node", arguments: ["a.js"], environment: [DiscoveredValue(name: "A", value: "1")]),
            sources: [other])
        let different = DiscoveredMcpServer(name: "alpha", transport: .stdio(command: "node", arguments: ["b.js"], environment: []), sources: [other])
        let merged = McpDiscovery.merge([first, same, different, first])
        #expect(merged.count == 2)
        #expect(merged[0].sources == [source, other])
        #expect(merged[0].id != merged[1].id)
        #expect(merged[1].name == "alpha")
    }

    @Test func scanReadsEverySourceFromASyntheticHome() throws {
        let home = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: home) }
        let entry = #"{"mcpServers":{"tmetric":{"command":"node","args":["/path/to/tmetric.js"],"env":{"TMETRIC_API_TOKEN":"test-token"}}}}"#
        try write(entry, to: home + "/.claude.json")
        try write(entry, to: home + "/.claude-work/.claude.json")
        try write(#"{"projects":{"/p":{"mcpServers":{"scoped":{"command":"npx"}}}}}"#, to: home + "/.claude-private/.claude.json")
        try write(#"{"mcpServers":{"cursorOnly":{"url":"https://cursor.example.com"}}}"#, to: home + "/.cursor/mcp.json")
        try write(
            #"{"mcpServers":{"desktop":{"command":"uvx","args":["tool"]}}}"#,
            to: home + "/Library/Application Support/Claude/claude_desktop_config.json")
        try write(#"{"mcpServers":{"repoServer":{"command":"./run.sh"}}}"#, to: home + "/Projects/repo-one/.mcp.json")
        try FileManager.default.createDirectory(atPath: home + "/Projects/repo-two", withIntermediateDirectories: true)
        let discovery = McpDiscovery(homeDirectory: home, projectFolders: [home + "/Projects/repo-one", home + "/Projects/repo-two"])
        let servers = discovery.scan()
        #expect(Set(servers.map(\.name)) == ["tmetric", "scoped", "cursorOnly", "desktop", "repoServer"])
        let tmetric = try #require(servers.first { $0.name == "tmetric" })
        #expect(tmetric.sources.map(\.label) == ["Claude · default", "Claude · work"])
        #expect(try #require(servers.first { $0.name == "scoped" }).sources.map(\.label) == ["Claude · private"])
        #expect(
            try #require(servers.first { $0.name == "repoServer" }).sources == [
                DiscoverySource(label: "Project · repo-one", scope: .project, path: home + "/Projects/repo-one/.mcp.json")
            ])
        #expect(try #require(servers.first { $0.name == "cursorOnly" }).sources.map(\.label) == ["Cursor"])
        #expect(try #require(servers.first { $0.name == "desktop" }).sources.map(\.label) == ["Claude Desktop"])
    }

    @Test func scanWithoutAnyFileFindsNothing() {
        let home = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        #expect(McpDiscovery(homeDirectory: home).scan().isEmpty)
    }

    @Test func alreadyAddedServersAreMarkedByTransportIdentity() throws {
        let server = DiscoveredMcpServer(name: "alpha", transport: .stdio(command: "node", arguments: ["a.js"], environment: []), sources: [source])
        let remote = DiscoveredMcpServer(name: "remote", transport: .http(url: "https://mcp.example.com", headers: []), sources: [source])
        let accounts = [
            try #require(server.makeSubmission(id: UUID(), name: "Renamed locally")).account,
            try #require(
                DiscoveredMcpServer(name: "x", transport: .http(url: "https://other.example.com", headers: []), sources: []).makeSubmission(
                    id: UUID(), name: "x")
            ).account,
        ]
        let marked = McpDiscovery.markAlreadyAdded([server, remote], existing: accounts)
        #expect(marked.map(\.isAlreadyAdded) == [true, false])
    }

    @Test func submissionSendsSecretsToTheSecretStoreOnly() throws {
        let transport = DiscoveredTransport.stdio(
            command: "node", arguments: ["/path/to/server.js"],
            environment: [DiscoveredValue(name: "TMETRIC_API_TOKEN", value: "test-token"), DiscoveredValue(name: "MODE", value: "fast")])
        let id = UUID()
        let submission = try #require(
            DiscoveredMcpServer(name: "tmetric", transport: transport, sources: [source]).makeSubmission(id: id, name: "tmetric"))
        let reference = CustomAccountKeys.entry(for: id, scope: "env", name: "TMETRIC_API_TOKEN")
        #expect(submission.secrets == [reference: "test-token"])
        let encoded = String(decoding: try JSONEncoder().encode(submission.account), as: UTF8.self)
        #expect(!encoded.contains("test-token"))
        #expect(encoded.contains("fast"))
        #expect(submission.account.secretReferences == [reference])
    }

    @Test func invalidServerNamesProduceNoSubmission() {
        let server = DiscoveredMcpServer(
            name: "alpha", transport: .stdio(command: "node", arguments: [], environment: [DiscoveredValue(name: "BAD NAME", value: "x")]),
            sources: [source])
        #expect(server.makeSubmission(id: UUID(), name: "alpha") == nil)
    }

    @Test func nameClashesGetASourceSuffixThenANumber() {
        let server = DiscoveredMcpServer(name: "alpha", transport: .stdio(command: "node", arguments: [], environment: []), sources: [source])
        #expect(DiscoveredMcpServer.uniqueName(for: server, taken: []) == "alpha")
        #expect(DiscoveredMcpServer.uniqueName(for: server, taken: ["Alpha"]) == "alpha (Claude · work)")
        #expect(DiscoveredMcpServer.uniqueName(for: server, taken: ["alpha", "alpha (Claude · work)"]) == "alpha (Claude · work) 2")
    }

    @Test func tmetricLookingServersMapToTheIntegration() {
        let byName = DiscoveredMcpServer(name: "My-TMetric", transport: .stdio(command: "node", arguments: [], environment: []), sources: [])
        let byArgument = DiscoveredMcpServer(
            name: "time", transport: .stdio(command: "node", arguments: ["/path/to/tmetric-mcp/dist/index.js"], environment: []), sources: [])
        let unrelated = DiscoveredMcpServer(name: "other", transport: .http(url: "https://tmetric.example.com", headers: []), sources: [])
        #expect(McpKnownIntegrations.integration(for: byName) == .tmetric)
        #expect(McpKnownIntegrations.integration(for: byArgument) == .tmetric)
        #expect(McpKnownIntegrations.integration(for: unrelated) == nil)
    }
}
