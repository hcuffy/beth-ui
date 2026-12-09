import Foundation

public struct AIResolveService: Sendable {
    public static let timeout: TimeInterval = 120

    private let source: ClaudeExecutableSource
    private let runner: any CommandRunner

    public init(source: ClaudeExecutableSource = .automatic, runner: any CommandRunner = ProcessCommandRunner(timeout: AIResolveService.timeout)) {
        self.source = source
        self.runner = runner
    }

    public init(executable: String?, runner: any CommandRunner) {
        self.init(source: .fixed(executable), runner: runner)
    }

    public static func arguments(modelId: String?) throws(AIResolveError) -> [String] {
        guard let modelArguments = ClaudeModel.modelArguments(for: modelId) else { throw .invalidModel }
        return ["-p"] + modelArguments + [
            "--output-format", "json", "--strict-mcp-config", "--disable-slash-commands", "--no-session-persistence",
            "--settings", #"{"disableAllHooks":true}"#, "--tools", "",
        ]
    }

    public func resolve(prompt: String, modelId: String?, validIndexes: Set<Int>) async throws(AIResolveError) -> [AIProposal] {
        let arguments = try Self.arguments(modelId: modelId)
        guard let location = await source.location() else { throw .executableNotFound }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("beth-ai-" + UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw .launchFailed(error.localizedDescription)
        }
        defer { try? FileManager.default.removeItem(at: directory) }
        var request = CommandRequest(executable: location.executable, arguments: arguments, workingDirectory: directory.path)
        request.standardInput = prompt
        request.environmentOverrides = ["PATH": location.searchPath]
        let result: CommandResult
        do {
            result = try await runner.run(request)
        } catch CommandRunnerError.timedOut {
            throw .timedOut
        } catch CommandRunnerError.launchFailed(let detail) {
            throw .launchFailed(detail)
        } catch {
            throw .launchFailed("The request was cancelled.")
        }
        guard result.exitCode == 0 else {
            let detail = [result.standardError, result.standardOutput].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first {
                !$0.isEmpty
            }
            throw .modelFailure(detail ?? "exit code \(result.exitCode)")
        }
        return try AIResolveParser.parse(result.standardOutput, validIndexes: validIndexes)
    }
}
