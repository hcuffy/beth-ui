import Foundation
import Testing

@testable import BethCore

struct PluginMcpSourceTests {
    @Test func findsServersInMcpFileAndManifest() throws {
        let fixture = try PluginFixtureHome()
        let root = try fixture.installPlugin(name: "demo")
        let base = ".claude/plugins/cache/demo-market/demo/1.0.0/"
        try fixture.write(
            #"{"mcpServers":{"alpha":{"command":"${CLAUDE_PLUGIN_ROOT}/bin/run","args":["--root","${CLAUDE_PLUGIN_ROOT}/data"],"env":{"API_TOKEN":"test-token"}}}}"#,
            to: base + ".mcp.json")
        try fixture.write(#"{"mcpServers":{"beta":{"url":"https://example.com/mcp"}}}"#, to: base + ".claude-plugin/plugin.json")
        let servers = PluginMcpSource(homeDirectory: fixture.home).servers()
        #expect(servers.map(\.name) == ["alpha", "beta"])
        guard case .stdio(let command, let arguments, let environment) = servers[0].transport else {
            Issue.record("expected stdio")
            return
        }
        #expect(command == root + "/bin/run")
        #expect(arguments == ["--root", root + "/data"])
        #expect(environment.first?.isSecret == true)
        #expect(servers[0].primarySource?.label == PluginMcpSource.label)
        #expect(servers[1].transport.badge == "HTTP")
    }

    @Test func flatMcpFileIsAccepted() throws {
        let fixture = try PluginFixtureHome()
        _ = try fixture.installPlugin(name: "demo")
        try fixture.write(#"{"gamma":{"command":"node","args":["x.js"]}}"#, to: ".claude/plugins/cache/demo-market/demo/1.0.0/.mcp.json")
        #expect(PluginMcpSource(homeDirectory: fixture.home).servers().map(\.name) == ["gamma"])
    }

    @Test func discoveryScanMergesPluginServers() throws {
        let fixture = try PluginFixtureHome()
        _ = try fixture.installPlugin(name: "demo")
        try fixture.write(
            #"{"mcpServers":{"alpha":{"command":"node","args":["a.js"]}}}"#, to: ".claude/plugins/cache/demo-market/demo/1.0.0/.mcp.json")
        try fixture.write(#"{"mcpServers":{"alpha":{"command":"node","args":["a.js"]}}}"#, to: ".claude.json")
        let servers = McpDiscovery(homeDirectory: fixture.home).scan()
        #expect(servers.count == 1)
        #expect(servers[0].sources.map(\.label) == ["Claude · default", PluginMcpSource.label])
    }

    @Test func malformedFilesGiveNoServers() throws {
        let fixture = try PluginFixtureHome()
        _ = try fixture.installPlugin(name: "demo")
        try fixture.write("{oops", to: ".claude/plugins/cache/demo-market/demo/1.0.0/.mcp.json")
        #expect(PluginMcpSource(homeDirectory: fixture.home).servers().isEmpty)
    }

    @Test func paletteEntriesDescribeRunnables() {
        var item = PluginRunnable(configPath: "/c", kind: .pluginCommand, name: "plan", invocation: "/demo:plan")
        item.description = "Plan\u{1B} it"
        let entries = PluginPaletteEntries.entries([item])
        #expect(entries.first?.item.title == "Run /demo:plan")
        #expect(entries.first?.item.subtitle == "Plan it")
        #expect(entries.first?.item.group == .plugin)
    }
}
