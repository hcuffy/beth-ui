import Foundation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct PluginsStoreTests {
    private func makeStore(_ fixture: PluginFixtureHome, log: RequestLog, output: String = "done") -> PluginsStore {
        let runner = FakeCommandRunner { request in
            log.record(request)
            return CommandResult(standardOutput: output)
        }
        let location = ClaudeLocation(executable: "/usr/local/bin/claude", searchPath: "/usr/local/bin")
        return PluginsStore(
            dependencies: PluginsDependencies(
                runner: runner, discovery: SessionDiscovery(homeDirectory: fixture.home), locateClaude: { location }))
    }

    @Test func refreshLoadsFoldersAndRunnables() async throws {
        let fixture = try PluginFixtureHome()
        _ = try fixture.installPlugin(name: "demo")
        try fixture.write("---\ndescription: Hi\n---\n", to: ".claude/plugins/cache/demo-market/demo/1.0.0/commands/hello.md")
        let store = makeStore(fixture, log: RequestLog())
        await store.refresh()
        #expect(store.hasLoaded)
        #expect(store.folders.count == 1)
        #expect(store.runnables.map(\.invocation) == ["/demo:hello"])
        #expect(store.selectedFolder?.config.isDefault == true)
    }

    @Test func detailsRunsReadOnlyCommand() async throws {
        let fixture = try PluginFixtureHome()
        let log = RequestLog()
        let store = makeStore(fixture, log: log, output: "tokens: 12")
        await store.details(pluginId: "demo@demo-market", config: fixture.config)
        #expect(log.requests.map(\.arguments) == [["plugin", "details", "demo@demo-market"]])
        #expect(store.lastResult?.output == "tokens: 12")
        #expect(store.lastResult?.isSuccess == true)
    }

    @Test func enableRescansAfterwards() async throws {
        let fixture = try PluginFixtureHome()
        _ = try fixture.installPlugin(name: "demo", enabled: false)
        let store = makeStore(fixture, log: RequestLog())
        await store.refresh()
        #expect(store.folders.first?.plugins.first?.isEnabled == false)
        try fixture.write(#"{"enabledPlugins":{"demo@demo-market":true}}"#, to: ".claude/settings.json")
        let plan = try PluginCommandPlan(action: .enable, pluginId: "demo@demo-market", config: fixture.config)
        await store.perform(plan)
        #expect(store.folders.first?.plugins.first?.isEnabled == true)
        #expect(store.lastResult?.plan == plan)
    }

    @Test func failureAndMissingClaudeAreReported() async throws {
        let fixture = try PluginFixtureHome()
        let failing = PluginsStore(
            dependencies: PluginsDependencies(
                runner: FakeCommandRunner { _ in CommandResult(standardOutput: "", standardError: "nope", exitCode: 1) },
                discovery: SessionDiscovery(homeDirectory: fixture.home),
                locateClaude: { ClaudeLocation(executable: "/x/claude", searchPath: "/x") }))
        let plan = try PluginCommandPlan(action: .disable, pluginId: "demo", config: fixture.config)
        await failing.perform(plan)
        #expect(failing.lastResult?.isSuccess == false)
        #expect(failing.lastResult?.output == "nope")
        let missing = PluginsStore(
            dependencies: PluginsDependencies(
                runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }, discovery: SessionDiscovery(homeDirectory: fixture.home),
                locateClaude: { nil }))
        await missing.perform(plan)
        #expect(missing.lastResult?.output == PluginPlanError.claudeNotFound.message)
    }

    @Test func outputIsCapped() async throws {
        let fixture = try PluginFixtureHome()
        let store = makeStore(fixture, log: RequestLog(), output: String(repeating: "z", count: PluginCommandPlan.outputLimit * 2))
        await store.details(pluginId: "demo", config: fixture.config)
        #expect((store.lastResult?.output.utf8.count ?? 0) < PluginCommandPlan.outputLimit + 100)
    }
}
