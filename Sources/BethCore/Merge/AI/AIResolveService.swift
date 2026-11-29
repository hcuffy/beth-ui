import Foundation

public struct AIResolveService: Sendable {
    public static let timeout: TimeInterval = 120
    public static let searchDirectories = [
        NSHomeDirectory() + "/.claude/local", NSHomeDirectory() + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin",
        NSHomeDirectory() + "/.npm-global/bin", NSHomeDirectory() + "/.bun/bin",
    ]

    private let executable: String?
    private let runner: any CommandRunner

    public init(executable: String? = AIResolveService.locate(), runner: any CommandRunner = ProcessCommandRunner(timeout: AIResolveService.timeout))
    {
        self.executable = executable
        self.runner = runner
    }

    public static func locate(in directories: [String] = searchDirectories) -> String? {
        directories.map { $0 + "/claude" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    public static func arguments(modelId: String) throws(AIResolveError) -> [String] {
        guard ClaudeModel.isValidIdentifier(modelId) else { throw .invalidModel }
        return [
            "-p", "--model", modelId, "--output-format", "json", "--strict-mcp-config", "--disable-slash-commands", "--no-session-persistence",
            "--settings", #"{"disableAllHooks":true}"#, "--tools", "",
        ]
    }

    public func resolve(prompt: String, modelId: String, validIndexes: Set<Int>) async throws(AIResolveError) -> [AIProposal] {
        let arguments = try Self.arguments(modelId: modelId)
        guard let executable else { throw .executableNotFound }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("beth-ai-" + UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw .launchFailed(error.localizedDescription)
        }
        defer { try? FileManager.default.removeItem(at: directory) }
        var request = CommandRequest(executable: executable, arguments: arguments, workingDirectory: directory.path)
        request.standardInput = prompt
        let searchPath = (Self.searchDirectories + [ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
        request.environmentOverrides = ["PATH": searchPath]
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
