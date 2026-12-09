import Testing

@testable import BethCore

struct ModelArgumentsTests {
    @Test func defaultAddsNoModelArgument() {
        #expect(ClaudeModel.modelArguments(for: nil) == [])
    }

    @Test func overrideAddsTheModelArgument() {
        #expect(ClaudeModel.modelArguments(for: "claude-sonnet-5-5") == ["--model", "claude-sonnet-5-5"])
    }

    @Test func invalidIdentifiersAreRejected() {
        for hostile in ["", "a b", "--help", "x;rm", "$(id)"] {
            #expect(ClaudeModel.modelArguments(for: hostile) == nil)
        }
    }

    @Test func terminalLaunchWithoutModelHasNoModelOption() throws {
        let plain = try TerminalLaunch.claude(modelId: nil)
        #expect(plain.script == "claude; exec \"$SHELL\" -l")
        #expect(plain.arguments.isEmpty)
        let prompt = try TerminalLaunch.claude(modelId: nil, prompt: "hello")
        #expect(prompt.script == "claude -- \"$1\"; exec \"$SHELL\" -l")
        #expect(prompt.arguments == ["hello"])
        let plan = try TerminalLaunch.claude(modelId: nil, prompt: "hello", isPlanMode: true)
        #expect(plan.script == "claude --permission-mode plan -- \"$1\"; exec \"$SHELL\" -l")
        #expect(plan.arguments == ["hello"])
    }

    @Test func terminalLaunchWithModelKeepsTheModelOption() throws {
        let prompt = try TerminalLaunch.claude(modelId: "claude-opus-5-5", prompt: "hello")
        #expect(prompt.script == TerminalLaunch.claudePromptScript)
        #expect(prompt.arguments == ["claude-opus-5-5", "hello"])
    }

    @Test func terminalLaunchRejectsInvalidModelWhenPromptIsGiven() {
        #expect(throws: TerminalLaunchError.invalidModelId("--x")) { try TerminalLaunch.claude(modelId: "--x", prompt: "hello") }
    }

    @Test func backgroundRunsOmitTheModelByDefault() throws {
        let arguments = try AIResolveService.arguments(modelId: nil)
        #expect(!arguments.contains("--model"))
        #expect(arguments.first == "-p")
        #expect(try AIResolveService.arguments(modelId: "claude-haiku-5-5").starts(with: ["-p", "--model", "claude-haiku-5-5"]))
    }

    @Test func herdrCommandOmitsTheModelByDefault() {
        let text = HerdrClaudeCommand.text(modelId: nil, promptFile: "/Users/example/p.txt")
        #expect(text == "claude -- \"$(cat '/Users/example/p.txt' && rm -f '/Users/example/p.txt')\"")
    }
}
