import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct AIResolveTests {
    private func session() -> MergeSession {
        MergeSession(base: "a\nb\nc\nd\ne\n", ours: "X\nb\nc\nd\nX\n", theirs: "Y\nb\nc\nd\nY\n")
    }

    @Test func promptContainsPathLanguageLabelsAndSides() {
        let inputs = AIResolvePrompt.inputs(from: session())
        let labels = ConflictLabels(ours: "Upstream (main)", theirs: "Your commit (abc1234 Add)")
        let prompt = AIResolvePrompt.build(path: "Sources/App.swift", labels: labels, chunks: inputs)
        #expect(prompt.contains("File: Sources/App.swift"))
        #expect(prompt.contains("Language: Swift"))
        #expect(prompt.contains("Upstream (main)") && prompt.contains("Your commit (abc1234 Add)"))
        #expect(prompt.contains("<conflict index=\"0\">") && prompt.contains("<conflict index=\"2\">"))
        #expect(prompt.contains("<ours>\nX\n</ours>") && prompt.contains("<theirs>\nY\n</theirs>") && prompt.contains("<base>\na\n</base>"))
        #expect(prompt.contains("\"resolutions\""))
    }

    @Test func contextIsLimitedToTwentyLines() {
        let lines = (0..<100).map { "l\($0)" }
        var oursLines = lines
        oursLines[50] = "ours"
        var theirsLines = lines
        theirsLines[50] = "theirs"
        let text = { (values: [String]) in values.joined(separator: "\n") + "\n" }
        let inputs = AIResolvePrompt.inputs(from: MergeSession(base: text(lines), ours: text(oursLines), theirs: text(theirsLines)))
        #expect(inputs.count == 1)
        #expect(inputs[0].before == Array(lines[30..<50]) && inputs[0].after == Array(lines[51..<71]))
    }

    @Test func resolvedConflictsAreNotSent() {
        var current = session()
        current.resolve(0, as: .acceptOurs)
        #expect(AIResolvePrompt.inputs(from: current).map(\.index) == [2])
    }

    @Test func languagesComeFromTheExtension() {
        #expect(AIResolvePrompt.language(forPath: "a/b.TSX") == "TypeScript (TSX)")
        #expect(AIResolvePrompt.language(forPath: "Makefile") == "plain text")
        #expect(AIResolvePrompt.language(forPath: "x.zig") == "zig")
    }

    @Test func validResponseIsParsed() throws {
        let output = #"{"resolutions":[{"index":2,"text":"b\nc","explanation":"merged"},{"index":0,"text":"XY","explanation":"both"}]}"#
        let proposals = try AIResolveParser.parse(output, validIndexes: [0, 2])
        #expect(proposals.map(\.chunkIndex) == [0, 2])
        #expect(proposals[1].lines == ["b", "c"] && proposals[0].explanation == "both")
    }

    @Test func cliEnvelopeAndSurroundingTextAreHandled() throws {
        let inner = "Here you go:\n```json\n{\"resolutions\":[{\"index\":0,\"text\":\"a {brace} \\\"q\\\"\",\"explanation\":\"x\"}]}\n```\nDone."
        let envelope = try JSONSerialization.data(withJSONObject: ["type": "result", "is_error": false, "result": inner])
        let proposals = try AIResolveParser.parse(String(decoding: envelope, as: UTF8.self), validIndexes: [0])
        #expect(proposals.first?.text == "a {brace} \"q\"")
    }

    @Test func malformedResponsesThrow() {
        #expect(throws: AIResolveError.invalidResponse) { try AIResolveParser.parse("sorry, I cannot do that", validIndexes: [0]) }
        #expect(throws: AIResolveError.invalidResponse) { try AIResolveParser.parse(#"{"resolutions":[{"index":0,"text":"#, validIndexes: [0]) }
        #expect(throws: AIResolveError.invalidResponse) { try AIResolveParser.parse(#"{"resolutions":"no"}"#, validIndexes: [0]) }
    }

    @Test func entriesWithoutValidIndexAreSkipped() throws {
        let output =
            #"{"resolutions":[{"text":"no index"},{"index":9,"text":"unknown"},{"index":0,"text":"ok"},{"index":0,"text":"duplicate"},{"index":1}]}"#
        let proposals = try AIResolveParser.parse(output, validIndexes: [0, 1])
        #expect(proposals == [AIProposal(chunkIndex: 0, text: "ok", explanation: "")])
        #expect(throws: AIResolveError.noUsableResolutions) { try AIResolveParser.parse(#"{"resolutions":[{"text":"x"}]}"#, validIndexes: [0]) }
    }

    @Test func cliErrorsAreReported() {
        let output = #"{"type":"result","is_error":true,"result":"Not logged in"}"#
        #expect(throws: AIResolveError.modelFailure("Not logged in")) { try AIResolveParser.parse(output, validIndexes: [0]) }
    }

    @Test func argumentsDisableToolsAndMcpAndValidateTheModel() throws {
        let arguments = try AIResolveService.arguments(modelId: "claude-sonnet-5-5")
        #expect(arguments.starts(with: ["-p", "--model", "claude-sonnet-5-5", "--output-format", "json"]))
        #expect(arguments.contains("--strict-mcp-config"))
        #expect(Array(arguments.suffix(2)) == ["--tools", ""])
        #expect(throws: AIResolveError.invalidModel) { try AIResolveService.arguments(modelId: "--dangerous") }
    }

    @Test func serviceSendsThePromptOnStandardInputInAnEmptyDirectory() async throws {
        let runner = FakeCommandRunner { request in
            #expect(request.standardInput == "PROMPT")
            #expect(request.executable == "/fake/claude")
            #expect(request.workingDirectory?.contains("beth-ai-") == true)
            return CommandResult(standardOutput: #"{"resolutions":[{"index":0,"text":"z","explanation":"e"}]}"#)
        }
        let service = AIResolveService(executable: "/fake/claude", runner: runner)
        let proposals = try await service.resolve(prompt: "PROMPT", modelId: "claude-sonnet-5-5", validIndexes: [0])
        #expect(proposals.count == 1)
    }

    @Test func missingExecutableAndFailureExitAreErrors() async {
        let missing = AIResolveService(executable: nil, runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") })
        await #expect(throws: AIResolveError.executableNotFound) { try await missing.resolve(prompt: "p", modelId: "m", validIndexes: [0]) }
        let failing = AIResolveService(
            executable: "/x", runner: FakeCommandRunner { _ in CommandResult(standardOutput: "", standardError: "boom", exitCode: 1) })
        await #expect(throws: AIResolveError.modelFailure("boom")) { try await failing.resolve(prompt: "p", modelId: "m", validIndexes: [0]) }
    }

    @Test func standardInputReachesARealProcess() async throws {
        var request = CommandRequest(executable: "/bin/cat", arguments: [])
        request.standardInput = "hello stdin"
        let result = try await ProcessCommandRunner().run(request)
        #expect(result.standardOutput == "hello stdin")
    }
}

@Suite(.usesPipes)
@MainActor
struct AIResolveSettingsTests {
    @Test func toggleDefaultsOffAndIsRemembered() throws {
        let suite = "beth.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(userDefaults: defaults)
        #expect(!settings.aiResolveEnabled)
        settings.aiResolveEnabled = true
        let reloaded = AppSettings(userDefaults: defaults)
        #expect(reloaded.aiResolveEnabled)
        #expect(ModelRole.worker.additionalUse != nil && ModelRole.advisor.additionalUse == nil)
    }
}
