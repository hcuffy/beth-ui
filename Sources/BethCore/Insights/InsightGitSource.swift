import Foundation

struct InsightGitSource: InsightSource {
    static let historyDays = 30
    static let maximumCommits = 1000
    static let unquotedPathsEnvironment = ["GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "core.quotePath", "GIT_CONFIG_VALUE_0": "false"]

    let runner: any CommandRunner
    let approvals: any RepositoryApprovals
    let limiter: AsyncSemaphore

    init(runner: any CommandRunner, approvals: any RepositoryApprovals, limiter: AsyncSemaphore = .git) {
        self.runner = runner
        self.approvals = approvals
        self.limiter = limiter
    }

    func isEnabled(in selection: InsightSourceSelection) -> Bool { selection.git }

    func collect(context: InsightScanContext) async -> InsightSourceOutput {
        let paths = InsightRepositoryFinder.find(roots: context.request.roots, fileSystem: context.fileSystem)
        let since = context.now - Double(Self.historyDays) * InsightAnalysisInput.day
        var logs: [InsightGitRepositoryLog] = []
        var skipped = 0
        for path in paths {
            guard !Task.isCancelled else { break }
            switch await readLog(path: path, since: since) {
            case .log(let commits): logs.append(InsightGitRepositoryLog(name: (path as NSString).lastPathComponent, commits: commits))
            case .needsApproval: skipped += 1
            case .unavailable: continue
            }
        }
        let input = InsightAnalysisInput(now: context.now, skills: nil, sessions: nil, trackedKeys: context.request.trackedSignalKeys)
        let signals = InsightGitSignals.detect(repositories: logs, input: input)
        return InsightSourceOutput(insights: signals.insights, occurrences: signals.occurrences, skippedRepositoryCount: skipped)
    }

    private enum Outcome {
        case log([InsightGitCommit])
        case needsApproval
        case unavailable
    }

    private func readLog(path: String, since: Date) async -> Outcome {
        do {
            let probe = try GitInvocation.configProbe(from: await execute(GitInvocation.request(GitInvocation.configProbeArguments, path: path)))
            if let probe, !approvals.isApproved(path: path, fingerprint: probe.fingerprint) { return .needsApproval }
            let formatter = ISO8601DateFormatter()
            let arguments = [
                "log", "--since=\(formatter.string(from: since))", "--no-merges", "--name-only", "--max-count=\(Self.maximumCommits)",
                InsightGitLogParser.format,
            ]
            var request = GitInvocation.request(arguments, path: path)
            request.environmentOverrides.merge(Self.unquotedPathsEnvironment) { _, override in override }
            let result = try await execute(request)
            guard result.exitCode == 0 else { return .unavailable }
            return .log(InsightGitLogParser.parse(result.standardOutput))
        } catch {
            return .unavailable
        }
    }

    private func execute(_ request: CommandRequest) async throws -> CommandResult {
        let runner = runner
        return try await limiter.withPermit {
            try Task.checkCancellation()
            return try await runner.run(request)
        }
    }
}
