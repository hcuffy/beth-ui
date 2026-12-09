import Foundation

public protocol TaskAssisting: Sendable {
    func answer(prompt: String, modelId: String?) async throws(AIResolveError) -> String
}

public struct TaskAssistantService: TaskAssisting {
    private let source: ClaudeExecutableSource
    private let runner: any CommandRunner

    public init(source: ClaudeExecutableSource = .automatic, runner: any CommandRunner = ProcessCommandRunner(timeout: AIResolveService.timeout)) {
        self.source = source
        self.runner = runner
    }

    public init(executable: String?, runner: any CommandRunner) {
        self.init(source: .fixed(executable), runner: runner)
    }

    public func answer(prompt: String, modelId: String?) async throws(AIResolveError) -> String {
        let arguments = try AIResolveService.arguments(modelId: modelId)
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
        return try Self.text(from: result)
    }

    private static func text(from result: CommandResult) throws(AIResolveError) -> String {
        let envelope = (try? JSONSerialization.jsonObject(with: Data(result.standardOutput.utf8))) as? [String: Any]
        let answer = envelope?["result"] as? String
        guard result.exitCode == 0, envelope?["is_error"] as? Bool != true else {
            throw .modelFailure(answer ?? "exit code \(result.exitCode)")
        }
        guard let answer else { throw .invalidResponse }
        return answer.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
