import Foundation
import Testing

@testable import BethCore

struct PluginCommandPlanTests {
    private let defaultConfig = ConfigDirectory(path: "/Users/example/.claude", label: "default", isDefault: true)
    private let workConfig = ConfigDirectory(path: "/Users/example/.claude-work", label: "work", isDefault: false)

    @Test func buildsArgvWithoutShellText() throws {
        let plan = try PluginCommandPlan(action: .enable, pluginId: "demo@market", config: defaultConfig)
        #expect(plan.arguments == ["plugin", "enable", "demo@market"])
        #expect(plan.environment.isEmpty)
        #expect(plan.preview == "claude plugin enable demo@market")
    }

    @Test func previewShowsConfigFolderPrefix() throws {
        let plan = try PluginCommandPlan(action: .uninstall, pluginId: "demo", config: workConfig)
        #expect(plan.preview == "CLAUDE_CONFIG_DIR=/Users/example/.claude-work claude plugin uninstall demo")
        let request = plan.request(executable: "/usr/local/bin/claude", searchPath: "/usr/local/bin:/usr/bin")
        #expect(request.executable == "/usr/local/bin/claude")
        #expect(request.arguments == plan.arguments)
        #expect(request.environmentOverrides["CLAUDE_CONFIG_DIR"] == workConfig.path)
        #expect(request.environmentOverrides["PATH"] == "/usr/local/bin:/usr/bin")
    }

    @Test func rejectsUnsafePluginIds() {
        for id in ["", "-rf", "a b", "a;b", "a@b@c", "@m", "a@", "a\nb", "$(x)"] {
            #expect(throws: PluginPlanError.invalidPluginId) { try PluginCommandPlan(action: .update, pluginId: id, config: defaultConfig) }
        }
    }

    @Test func capsAndSanitizesOutput() {
        let big = String(repeating: "y", count: PluginCommandPlan.outputLimit + 500)
        let text = PluginCommandPlan.cappedOutput(CommandResult(standardOutput: "ok\u{1B}[0m\n", standardError: big, exitCode: 0))
        #expect(text.hasPrefix("ok[0m\n"))
        #expect(text.utf8.count <= PluginCommandPlan.outputLimit + 100)
        #expect(text.hasSuffix("[output cut at 64 KB]"))
    }
}
