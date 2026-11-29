import Foundation
import Testing

@testable import BethCore

struct PluginIndexTests {
    private func fixture() throws -> (PluginFixtureHome, String) {
        let home = try PluginFixtureHome()
        let root = try home.installPlugin(name: "sprint-kit")
        try home.write(
            #"{"description":"Sprint helpers","version":"1.0.0"}"#,
            to: ".claude/plugins/cache/demo-market/sprint-kit/1.0.0/.claude-plugin/plugin.json")
        let base = ".claude/plugins/cache/demo-market/sprint-kit/1.0.0/"
        try home.write("---\ndescription: Plan it\nargument-hint: [team]\n---\nbody", to: base + "commands/plan.md")
        try home.write("name = 'ignored'", to: base + "commands/plan.toml")
        try home.write("---\ndescription: Bad\n---\n", to: base + "commands/bad name.md")
        try home.write("---\nname: review\ndescription: Review work\n---\n", to: base + "skills/review/SKILL.md")
        try home.write("---\nname: ../evil\n---\n", to: base + "skills/evil/SKILL.md")
        try home.write("# agent", to: base + "agents/helper.md")
        try home.write(#"{"hooks":{"PreToolUse":[],"Stop":[]}}"#, to: base + "hooks/hooks.json")
        try home.write(#"{"mcpServers":{"alpha":{"command":"node"}}}"#, to: base + ".mcp.json")
        return (home, root)
    }

    @Test func indexesPluginContentAndEnabledState() throws {
        let (home, root) = try fixture()
        let folder = PluginIndex.scan(home.config)
        let plugin = try #require(folder.plugins.first)
        #expect(plugin.pluginId == "sprint-kit@demo-market")
        #expect(plugin.installPath == root)
        #expect(plugin.isEnabled)
        #expect(plugin.description == "Sprint helpers")
        #expect(plugin.commands.map(\.invocation) == ["/sprint-kit:plan"])
        #expect(plugin.commands.first?.argumentHint == "[team]")
        #expect(plugin.skills.map(\.invocation) == ["/sprint-kit:review"])
        #expect(plugin.agentCount == 1)
        #expect(plugin.hookCount == 2)
        #expect(plugin.hookNames == ["PreToolUse", "Stop"])
        #expect(plugin.mcpServerCount == 1)
        #expect(folder.errors.isEmpty)
    }

    @Test func versionFallsBackToTheCacheFolderName() throws {
        let home = try PluginFixtureHome()
        let root = home.home + "/.claude/plugins/cache/demo-market/no-version/2.3.4"
        try home.write("{}", to: ".claude/plugins/cache/demo-market/no-version/2.3.4/.keep")
        try home.write(
            #"{"version":2,"plugins":{"no-version@demo-market":[{"scope":"user","installPath":"\#(root)"}]}}"#,
            to: ".claude/plugins/installed_plugins.json")
        try home.write(#"{"enabledPlugins":{"no-version@demo-market":true}}"#, to: ".claude/settings.json")
        #expect(PluginIndex.scan(home.config).plugins.first?.version == "2.3.4")
        #expect(PluginContentScanner.cacheFolderVersion(root: "/x/elsewhere/2.3.4").isEmpty)
    }

    @Test func missingEnabledEntryMeansDisabled() throws {
        let (home, _) = try fixture()
        try home.write("{}", to: ".claude/settings.json")
        let folder = PluginIndex.scan(home.config)
        #expect(folder.plugins.first?.isEnabled == false)
        #expect(folder.runnables.isEmpty)
    }

    @Test func standaloneSkillsAreListed() throws {
        let home = try PluginFixtureHome()
        try home.write("---\nname: notes\ndescription: Take notes\n---\n", to: ".claude/skills/notes/SKILL.md")
        try home.write("---\ndescription: No name\n---\n", to: ".claude/skills/fallback/SKILL.md")
        let folder = PluginIndex.scan(home.config)
        #expect(folder.standaloneSkills.map(\.invocation) == ["/fallback", "/notes"])
        #expect(folder.standaloneSkills.allSatisfy { $0.kind == .standaloneSkill })
        #expect(folder.runnables.count == 2)
    }

    @Test func malformedInstalledFileGivesErrorRow() throws {
        let home = try PluginFixtureHome()
        try home.write("{not json", to: ".claude/plugins/installed_plugins.json")
        let folder = PluginIndex.scan(home.config)
        #expect(folder.plugins.isEmpty)
        #expect(folder.errors.count == 1)
    }

    @Test func oversizedFilesAreSkipped() throws {
        let (home, _) = try fixture()
        let base = ".claude/plugins/cache/demo-market/sprint-kit/1.0.0/"
        let padding = String(repeating: "x", count: PluginFileReader.maximumFileSize + 10)
        try home.write("---\ndescription: Big\n---\n" + padding, to: base + "commands/big.md")
        let plugin = try #require(PluginIndex.scan(home.config).plugins.first)
        #expect(plugin.commands.map(\.name) == ["plan"])
    }

    @Test func badPluginNamesAreDropped() throws {
        let home = try PluginFixtureHome()
        try home.write(
            #"{"version":9,"plugins":{"bad name@market":[{"installPath":"/x"}],"good@market":[{"installPath":"/x/y"}],"../x@m":[{"installPath":"/x"}]}}"#,
            to: ".claude/plugins/installed_plugins.json")
        let folder = PluginIndex.scan(home.config)
        #expect(folder.plugins.map(\.pluginId) == ["good@market"])
    }

    @Test func marketplaceListsOnlyNotInstalledPlugins() throws {
        let (home, _) = try fixture()
        let location = home.home + "/.claude/plugins/marketplaces/demo-market"
        try home.write(
            #"{"demo-market":{"source":{},"installLocation":"\#(location)","lastUpdated":"x"}}"#, to: ".claude/plugins/known_marketplaces.json")
        try home.write(
            #"{"plugins":[{"name":"sprint-kit","description":"installed"},{"name":"new-one","description":"Fresh","version":"2"},{"name":"bad name"}]}"#,
            to: ".claude/plugins/marketplaces/demo-market/.claude-plugin/marketplace.json")
        let folder = PluginIndex.scan(home.config)
        #expect(folder.marketplacePlugins.map(\.pluginId) == ["new-one@demo-market"])
        #expect(folder.marketplacePlugins.first?.version == "2")
    }

    @Test func searchFiltersAllSections() throws {
        let (home, _) = try fixture()
        let folder = PluginIndex.scan(home.config)
        #expect(folder.filtered(matching: "review").plugins.count == 1)
        #expect(folder.filtered(matching: "nothing-like-this").plugins.isEmpty)
        #expect(folder.filtered(matching: "  ").plugins.count == 1)
    }
}
