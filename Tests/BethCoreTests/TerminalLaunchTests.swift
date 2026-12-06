import BethCore
import Foundation
import Testing

struct TerminalLaunchTests {
    @Test func claudeLaunchPassesModelAsArgumentNotScriptText() throws {
        let command = try TerminalLaunch.claude(modelId: "claude-opus-5-5")
        #expect(command.script == "claude --model \"$1\"; exec \"$SHELL\" -l")
        #expect(command.arguments == ["claude-opus-5-5"])
        #expect(!command.script.contains("claude-opus-5-5"))
        #expect(
            TerminalLaunch.shellArguments(for: command) == ["-l", "-i", "-c", "claude --model \"$1\"; exec \"$SHELL\" -l", "beth", "claude-opus-5-5"])
    }

    @Test func commandTabsUsePosixShellOnly() throws {
        let command = try TerminalLaunch.claude(modelId: "claude-opus-5-5")
        for name in ["sh", "bash", "zsh", "ksh", "dash"] {
            #expect(TerminalLaunch.executable(for: command, environment: ["SHELL": "/opt/bin/\(name)"]) == "/opt/bin/\(name)")
        }
        for name in ["fish", "nu", "xonsh"] {
            #expect(TerminalLaunch.executable(for: command, environment: ["SHELL": "/opt/bin/\(name)"]) == "/bin/zsh")
            #expect(TerminalLaunch.executable(for: nil, environment: ["SHELL": "/opt/bin/\(name)"]) == "/opt/bin/\(name)")
        }
        #expect(TerminalLaunch.executable(for: command, environment: [:]) == "/bin/zsh")
    }

    @Test func plainTabStartsLoginShellOnly() {
        #expect(TerminalLaunch.shellArguments(for: nil) == ["-l"])
    }

    @Test func hostileModelIdsAreRejected() {
        for hostile in ["", "a b", "x\u{3}y", "x;rm -rf ~", "$(id)", "a\nb", "a'b", "a\"b", "é", "x`y`", "-", "--help", "-x"] {
            #expect(throws: TerminalLaunchError.invalidModelId(hostile)) { try TerminalLaunch.claude(modelId: hostile) }
        }
    }

    @Test func validModelIdsAreAccepted() {
        for valid in ["claude-opus-5-5", "claude-sonnet-5-5[1m]", "us.anthropic.claude:v1", "a_b-C.9"] {
            #expect(ClaudeModel.isValidIdentifier(valid))
        }
    }

    @MainActor
    @Test func settingsRejectInvalidModelIds() {
        let suiteName = "beth-model-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(userDefaults: defaults)
        #expect(!settings.setModelId("bad id;", for: .worker))
        #expect(settings.modelId(for: .worker) == ModelRole.worker.defaultModelId)
        #expect(settings.setModelId("custom-model", for: .worker))
    }

    @Test func singleLineTitlesAreCleaned() {
        #expect(ControlCharacterSanitizer.singleLine("  user@host\u{1B}]0;x\u{7}:~\n\tdir  ") == "user@host]0;x:~  dir")
        #expect(ControlCharacterSanitizer.singleLine("\u{3}\u{1B}") == "")
    }

    @MainActor
    @Test func tabTitlesAreSanitizedAndBounded() {
        let defaults = UserDefaults(suiteName: "beth-title-\(UUID().uuidString)") ?? .standard
        let store = TerminalSessionStore(userDefaults: defaults)
        let identifier = store.openTab(TerminalTabRequest(workingDirectory: "/work/bad\u{1B}name"))
        #expect(store.tabs.first?.title == "badname")
        store.setTitle("ok\u{1B}[31m title\n", for: identifier)
        #expect(store.tabs.first?.title == "ok[31m title")
        store.setTitle(String(repeating: "x", count: 500), for: identifier)
        #expect(store.tabs.first?.title.count == TerminalSessionStore.maximumTitleLength)
        store.setTitle("\u{3}", for: identifier)
        #expect(store.tabs.first?.title.count == TerminalSessionStore.maximumTitleLength)
    }

    @Test func sanitizerStripsControlCharactersExceptTabAndNewline() {
        #expect(ControlCharacterSanitizer.sanitized("ls\u{3}\u{1B}[31m -la\r\n\tdone\u{7F}\u{85}\u{9B}") == "ls[31m -la\n\tdone")
        #expect(ControlCharacterSanitizer.sanitized("plain text é 日本") == "plain text é 日本")
        #expect(ControlCharacterSanitizer.sanitized("a\u{0}b\u{8}c\u{1F}d") == "abcd")
        #expect(ControlCharacterSanitizer.sanitized("pay\u{202E}gpj.exe\u{202C} \u{2066}x\u{2069}\u{200B}\u{FEFF}\u{2028}y") == "paygpj.exe xy")
        #expect(ControlCharacterSanitizer.sanitized("👨\u{200D}👩\u{200D}👧") == "👨\u{200D}👩\u{200D}👧")
        #expect(ControlCharacterSanitizer.singleLine("a\u{2028}b") == "a b")
        #expect(ControlCharacterSanitizer.sanitized("") == "")
    }
}

struct TerminalLaunchPromptTests {
    @Test func promptIsASeparateArgumentAfterDoubleDash() throws {
        let prompt = "Task ABC-1: $(rm -rf ~); `id` \"quoted\"\nsecond line"
        let command = try TerminalLaunch.claude(modelId: "claude-opus-5-5", prompt: prompt)
        #expect(command.script == "claude --model \"$1\" -- \"$2\"; exec \"$SHELL\" -l")
        #expect(command.arguments == ["claude-opus-5-5", prompt])
        #expect(!command.script.contains("rm"))
        #expect(
            TerminalLaunch.shellArguments(for: command) == ["-l", "-i", "-c", command.script, "beth", "claude-opus-5-5", prompt])
    }

    @Test func planModeAddsTheFlagAndKeepsThePromptAsData() throws {
        let command = try TerminalLaunch.claude(modelId: "claude-opus-5-5", prompt: "--help $(id)", isPlanMode: true)
        #expect(command.script == "claude --model \"$1\" --permission-mode plan -- \"$2\"; exec \"$SHELL\" -l")
        #expect(command.arguments == ["claude-opus-5-5", "--help $(id)"])
        let normal = try TerminalLaunch.claude(modelId: "claude-opus-5-5", prompt: "ok")
        #expect(!normal.script.contains("permission-mode"))
    }

    @Test func dashLeadingPromptsStayDataBecauseOfDoubleDash() throws {
        let command = try TerminalLaunch.claude(modelId: "claude-opus-5-5", prompt: "--dangerously-skip-permissions")
        #expect(command.arguments.last == "--dangerously-skip-permissions")
        #expect(command.script.contains(" -- \"$2\""))
    }

    @Test func invalidModelIdsAndPromptsAreRejected() {
        #expect(throws: TerminalLaunchError.invalidModelId("-x")) { try TerminalLaunch.claude(modelId: "-x", prompt: "ok") }
        #expect(throws: TerminalLaunchError.invalidPrompt) { try TerminalLaunch.claude(modelId: "claude-opus-5-5", prompt: "") }
        #expect(throws: TerminalLaunchError.invalidPrompt) { try TerminalLaunch.claude(modelId: "claude-opus-5-5", prompt: "a\u{0}b") }
    }
}
