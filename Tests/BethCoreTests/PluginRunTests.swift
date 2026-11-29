import Foundation
import Testing

@testable import BethCore

struct PluginRunTests {
    private func runnable(_ invocation: String = "/demo:plan", configPath: String) -> PluginRunnable {
        PluginRunnable(configPath: configPath, kind: .pluginCommand, name: "plan", invocation: invocation)
    }

    private func input(_ item: PluginRunnable, arguments: String = "") -> PluginRunInput {
        PluginRunInput(runnable: item, arguments: arguments, modelId: "claude-opus-5-5", workingDirectory: "/work/alpha")
    }

    @Test func promptIsInvocationPlusArguments() throws {
        let item = runnable(configPath: "/x")
        #expect(try PluginRun.prompt(for: item, arguments: "") == "/demo:plan")
        #expect(try PluginRun.prompt(for: item, arguments: "  team\nalpha\u{1B} ") == "/demo:plan team alpha")
    }

    @Test func refusesInvalidInvocationsAndArguments() {
        #expect(throws: PluginRunError.invalidInvocation) { try PluginRun.prompt(for: runnable("/a b", configPath: "/x"), arguments: "") }
        #expect(throws: PluginRunError.invalidInvocation) { try PluginRun.prompt(for: runnable("plan", configPath: "/x"), arguments: "") }
        #expect(throws: PluginRunError.invalidInvocation) { try PluginRun.prompt(for: runnable("/a:b:c", configPath: "/x"), arguments: "") }
        #expect(throws: PluginRunError.argumentsTooLong) {
            try PluginRun.prompt(for: runnable(configPath: "/x"), arguments: String(repeating: "a", count: PluginRun.argumentLimit + 1))
        }
        #expect(throws: PluginRunError.secretInArguments) {
            try PluginRun.prompt(for: runnable(configPath: "/x"), arguments: "token \(TestSecrets.githubToken)")
        }
    }

    @Test func defaultFolderNeedsNoEnvironment() throws {
        let fixture = try PluginFixtureHome()
        let request = try PluginRun.tabRequest(
            input(runnable(configPath: fixture.config.path), arguments: "alpha"), knownConfigs: [fixture.config], homeDirectory: fixture.home)
        #expect(request.environment.isEmpty)
        #expect(request.workingDirectory == "/work/alpha")
        #expect(
            request.launchCommand
                == TerminalLaunchCommand(script: TerminalLaunch.claudePromptScript, arguments: ["claude-opus-5-5", "/demo:plan alpha"]))
    }

    @Test func otherFolderSetsOnlyTheConfigVariable() throws {
        let fixture = try PluginFixtureHome()
        try FileManager.default.createDirectory(atPath: fixture.home + "/.claude-work", withIntermediateDirectories: true)
        let work = ConfigDirectory(path: fixture.home + "/.claude-work", label: "work", isDefault: false)
        let request = try PluginRun.tabRequest(
            input(runnable(configPath: work.path)), knownConfigs: [fixture.config, work], homeDirectory: fixture.home)
        #expect(request.environment == ["CLAUDE_CONFIG_DIR": work.path])
    }

    @Test func rejectsUnknownFoldersAndEnvironment() throws {
        let fixture = try PluginFixtureHome()
        #expect(throws: PluginRunError.unknownConfigDirectory) {
            try PluginRun.tabRequest(input(runnable(configPath: "/elsewhere")), knownConfigs: [fixture.config], homeDirectory: fixture.home)
        }
        #expect(throws: PluginRunError.invalidEnvironment) {
            try PluginRun.validate(environment: ["PATH": fixture.home], homeDirectory: fixture.home)
        }
        #expect(throws: PluginRunError.invalidEnvironment) {
            try PluginRun.validate(environment: ["CLAUDE_CONFIG_DIR": "/private/tmp"], homeDirectory: fixture.home)
        }
        #expect(throws: PluginRunError.invalidEnvironment) {
            try PluginRun.validate(environment: ["CLAUDE_CONFIG_DIR": fixture.home + "/missing"], homeDirectory: fixture.home)
        }
    }

    @Test func rejectsInvalidModelIds() throws {
        let fixture = try PluginFixtureHome()
        let bad = PluginRunInput(runnable: runnable(configPath: fixture.config.path), arguments: "", modelId: "-x", workingDirectory: "/w")
        #expect(throws: PluginRunError.launch(.invalidModelId("-x"))) {
            try PluginRun.tabRequest(bad, knownConfigs: [fixture.config], homeDirectory: fixture.home)
        }
    }
}
