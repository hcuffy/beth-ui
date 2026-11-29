import Foundation
import Testing

@testable import BethCore

struct HerdrClaudeTabTests {
    private let created =
        #"{"id":"cli:tab:create","result":{"root_pane":{"pane_id":"w8:p2","tab_id":"w8:t2"},"tab":{"tab_id":"w8:t2"},"type":"tab_created"}}"#

    private func makeDirectory() throws -> String {
        let path = NSTemporaryDirectory() + "beth-herdr-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    private func tab(directory: String, prompt: String = "Fix it\n```\n$(rm -rf ~) 'x'\n```") -> HerdrClaudeTab {
        HerdrClaudeTab(
            directory: "/Users/example/app", label: "ABC-5 Add export", modelId: "claude-opus-5-5", prompt: prompt,
            promptDirectory: directory + "/prompts")
    }

    @Test func quotesSingleQuotes() {
        #expect(HerdrClaudeCommand.singleQuoted("it's") == "'it'\\''s'")
    }

    @Test func commandNeverContainsThePrompt() {
        let text = HerdrClaudeCommand.text(modelId: "claude-opus-5-5", promptFile: "/Users/example/Library/Application Support/Beth/p.txt")
        #expect(
            text
                == "claude --model 'claude-opus-5-5' -- \"$(cat '/Users/example/Library/Application Support/Beth/p.txt' && rm -f '/Users/example/Library/Application Support/Beth/p.txt')\""
        )
    }

    @Test func parsesThePaneFromTabCreate() {
        #expect(HerdrClaudeCommand.paneId(fromTabCreated: created) == "w8:p2")
        #expect(HerdrClaudeCommand.paneId(fromTabCreated: "nope") == nil)
        #expect(HerdrClaudeCommand.paneId(fromTabCreated: #"{"result":{"root_pane":{"pane_id":"--x"}}}"#) == nil)
    }

    @Test func opensATabThenRunsTheCommandWithoutTheSecretPromptText() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = RequestLog()
        let runner = FakeCommandRunner { request in
            log.record(request)
            return CommandResult(standardOutput: request.arguments.contains("create") ? created : #"{"result":{"type":"ok"}}"#)
        }
        let request = tab(directory: directory)
        let paneId = try await HerdrClient(executable: "/x/herdr", runner: runner).openClaudeTab(request)
        #expect(paneId == "w8:p2")
        let calls = log.requests.map(\.arguments)
        #expect(calls[0] == ["tab", "create", "--cwd", "/Users/example/app", "--label", "ABC-5 Add export", "--focus"])
        #expect(calls[1][0...2] == ["pane", "run", "w8:p2"])
        #expect(calls[1].count == 4)
        #expect(!calls[1][3].contains("rm -rf ~"))
        let files = try FileManager.default.contentsOfDirectory(atPath: directory + "/prompts")
        let stored = try String(contentsOfFile: directory + "/prompts/" + (files.first ?? ""), encoding: .utf8)
        #expect(stored == request.prompt)
        #expect(calls[1][3].contains(files.first ?? "missing"))
        let permissions = try FileManager.default.attributesOfItem(atPath: directory + "/prompts/" + (files.first ?? ""))[.posixPermissions] as? Int
        #expect(permissions == 0o600)
    }

    @Test func failureRemovesThePromptFile() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let runner = FakeCommandRunner { _ in CommandResult(standardOutput: "", exitCode: 1) }
        await #expect(throws: HerdrTabError.failed("herdr exited with 1. Is herdr running?")) {
            try await HerdrClient(executable: "/x/herdr", runner: runner).openClaudeTab(tab(directory: directory))
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory + "/prompts").isEmpty)
    }

    @Test func invalidInputsRunNothing() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let log = RequestLog()
        let client = HerdrClient(
            executable: "/x/herdr",
            runner: FakeCommandRunner {
                log.record($0); return CommandResult(standardOutput: "")
            })
        var badModel = tab(directory: directory)
        badModel.modelId = "-x; rm"
        await #expect(throws: HerdrTabError.self) { try await client.openClaudeTab(badModel) }
        var emptyPrompt = tab(directory: directory)
        emptyPrompt.prompt = ""
        await #expect(throws: HerdrTabError.self) { try await client.openClaudeTab(emptyPrompt) }
        var relative = tab(directory: directory)
        relative.directory = "relative/path"
        await #expect(throws: HerdrTabError.self) { try await client.openClaudeTab(relative) }
        #expect(log.requests.isEmpty)
    }
}
