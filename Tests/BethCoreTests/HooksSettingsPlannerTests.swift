import Foundation
import Testing

@testable import BethCore

struct HooksSettingsPlannerTests {
    private let command = HookCommand.quoted("/home/user/Library/Application Support/Beth/hook.sh")

    private var planner: HooksSettingsPlanner { HooksSettingsPlanner(command: command) }

    private func json(_ text: String) -> Data { Data(text.utf8) }

    private func root(_ text: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    private let existing = """
        {"model":"opus","permissions":{"allow":["Bash(ls)"]},
         "hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"echo hi"}]}],"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"check"}]}]}}
        """

    @Test func installPreservesEverythingExisting() throws {
        let plan = try planner.plan(.install, for: json(existing))
        let result = try root(plan.after)
        #expect(result["model"] as? String == "opus")
        #expect((result["permissions"] as? [String: Any])?["allow"] as? [String] == ["Bash(ls)"])
        let hooks = try #require(result["hooks"] as? [String: Any])
        let start = try #require(hooks["SessionStart"] as? [[String: Any]])
        #expect(start.count == 2)
        #expect(((start[0]["hooks"] as? [[String: Any]])?.first?["command"] as? String) == "echo hi")
        #expect(hooks["PreToolUse"] != nil)
        for event in HooksSettingsPlanner.events { #expect(hooks[event] != nil) }
        let tool = try #require(hooks["PostToolUse"] as? [[String: Any]])
        #expect(tool[0]["matcher"] as? String == "*")
        let entry = try #require((tool[0]["hooks"] as? [[String: Any]])?.first)
        #expect(entry["command"] as? String == command)
        #expect(entry["timeout"] as? Int == 5)
        #expect(plan.diff.contains("+"))
    }

    @Test func installIsIdempotent() throws {
        let first = try planner.plan(.install, for: json(existing))
        let second = try planner.plan(.install, for: Data(first.after.utf8))
        #expect(!second.changesAnything)
        #expect(second.diff == "No changes.")
        #expect(planner.state(of: Data(first.after.utf8)) == .installed)
    }

    @Test func removeRestoresOriginalContent() throws {
        let installed = try planner.plan(.install, for: json(existing))
        let removed = try planner.plan(.remove, for: Data(installed.after.utf8))
        let original = try planner.plan(.remove, for: json(existing))
        #expect(removed.after == original.after)
        #expect(planner.state(of: Data(removed.after.utf8)) == .notInstalled)
        let hooks = try #require(try root(removed.after)["hooks"] as? [String: Any])
        #expect(hooks["Stop"] == nil)
        #expect(hooks["SessionStart"] != nil)
    }

    @Test func removeFromEmptyInstallationDropsHooksKeyOnlyWhenEmpty() throws {
        let installed = try planner.plan(.install, for: nil)
        let removed = try planner.plan(.remove, for: Data(installed.after.utf8))
        #expect(try root(removed.after)["hooks"] == nil)
    }

    @Test func stateReportsPartialAndUnreadable() throws {
        #expect(planner.state(of: nil) == .notInstalled)
        let installed = try planner.plan(.install, for: nil)
        var parsed = try root(installed.after)
        var hooks = try #require(parsed["hooks"] as? [String: Any])
        hooks["Stop"] = nil
        parsed["hooks"] = hooks
        let partial = try JSONSerialization.data(withJSONObject: parsed)
        #expect(planner.state(of: partial) == .partial)
        if case .unreadable = planner.state(of: json("{ nope")) {} else { Issue.record("expected unreadable") }
        if case .unreadable = planner.state(of: json("[1,2]")) {} else { Issue.record("expected unreadable") }
        if case .unreadable = planner.state(of: json("{\"hooks\":3}")) {} else { Issue.record("expected unreadable") }
        #expect(throws: HooksSettingsError.self) { try planner.plan(.install, for: json("{ nope")) }
    }

    @Test func missingFileStartsFromEmptyObject() throws {
        let plan = try planner.plan(.install, for: nil)
        #expect(plan.before == "{\n\n}\n" || plan.before.contains("{"))
        #expect(plan.changesAnything)
    }

    @Test func commandQuotingEscapesShellCharacters() {
        #expect(HookCommand.quoted("/a b/$x\"y") == "\"/a b/\\$x\\\"y\"")
    }
}
