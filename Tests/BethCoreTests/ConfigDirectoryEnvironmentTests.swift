import Foundation
import Testing

@testable import BethCore

struct ConfigDirectoryEnvironmentTests {
    @Test func environmentVariableAddsAFolderOutsideTheHomePattern() throws {
        let fixture = try PluginFixtureHome()
        try fixture.write("{}", to: ".claude/settings.json")
        try fixture.write("{}", to: "My Config/settings.json")
        let discovery = SessionDiscovery(homeDirectory: fixture.home, environment: ["CLAUDE_CONFIG_DIR": fixture.home + "/My Config/"])
        let configs = discovery.configDirectories()
        #expect(configs.map(\.path) == [fixture.home + "/.claude", fixture.home + "/My Config"])
        #expect(configs.map(\.label) == ["default", "My Config"])
        #expect(configs.map(\.isDefault) == [true, false])
    }

    @Test func runningProcessFoldersAreAddedOnceAndNamedFoldersAreNotDuplicated() throws {
        let fixture = try PluginFixtureHome()
        try fixture.write("{}", to: ".claude-work/settings.json")
        try fixture.write("{}", to: "elsewhere/projects/.keep")
        let discovery = SessionDiscovery(homeDirectory: fixture.home, environment: [:])
        let running = [fixture.home + "/elsewhere", fixture.home + "/elsewhere/", fixture.home + "/.claude-work"]
        let configs = discovery.configDirectories(runningConfigPaths: running)
        #expect(configs.map(\.path) == [fixture.home + "/.claude-work", fixture.home + "/elsewhere"])
    }

    @Test func unusableValuesAreIgnored() throws {
        let fixture = try PluginFixtureHome()
        try fixture.write("x", to: "plain/notes.txt")
        try fixture.write("x", to: "file")
        let discovery = SessionDiscovery(homeDirectory: fixture.home, environment: ["CLAUDE_CONFIG_DIR": "relative/path"])
        let running = ["", "/missing/folder", fixture.home + "/plain", fixture.home + "/file", "~/x"]
        #expect(discovery.configDirectories(runningConfigPaths: running).isEmpty)
    }

    @Test func mcpDiscoveryListsExtraFoldersClaudeFile() throws {
        let fixture = try PluginFixtureHome()
        try fixture.write("{}", to: "My Config/.claude.json")
        let discovery = McpDiscovery(homeDirectory: fixture.home, runningConfigPaths: [fixture.home + "/My Config"])
        let sources = discovery.sourceFiles().map(\.source)
        #expect(sources.contains { $0.path == fixture.home + "/My Config/.claude.json" && $0.label == "Claude · My Config" })
        #expect(sources.filter { $0.path.hasSuffix("/.claude.json") }.count == 2)
    }

    @Test func parsesConfigPathWithSpaces() {
        let spaced = "claude --x HOME=/Users/example CLAUDE_CONFIG_DIR=/Users/example/My Config TERM=xterm"
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: spaced) == "/Users/example/My Config")
        let last = "claude HOME=/Users/example CLAUDE_CONFIG_DIR=/Users/example/My Config/ \n"
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: last) == "/Users/example/My Config")
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: "claude XCLAUDE_CONFIG_DIR=/x") == nil)
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: "claude CLAUDE_CONFIG_DIR= TERM=x") == nil)
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: "claude CLAUDE_CONFIG_DIR=/a/b TERM=x") == "/a/b")
    }
}
