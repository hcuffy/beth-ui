import Foundation

public struct GitRepositoryQueries: Sendable {
    public static let recentCommitLimit = 15
    public static let pushPreviewLimit = 50

    private let runner: any CommandRunner
    private let limiter: AsyncSemaphore

    public init(runner: any CommandRunner, limiter: AsyncSemaphore = .git) {
        self.runner = runner
        self.limiter = limiter
    }

    public func recentCommits(path: String) async -> [CommitSummary] {
        let limit = String(Self.recentCommitLimit)
        return await output(["log", "--first-parent", "-n", limit, "--format=\(GitQueryParser.commitFormat)"], path: path).map(
            GitQueryParser.parseCommits) ?? []
    }

    public func stashes(path: String) async -> [StashEntry] {
        await output(["stash", "list", "--format=\(GitQueryParser.stashFormat)"], path: path).map(GitQueryParser.parseStashes) ?? []
    }

    public func commitsToPush(path: String, hasUpstream: Bool) async -> [CommitSummary] {
        let limit = "--max-count=\(Self.pushPreviewLimit)"
        let format = "--format=\(GitQueryParser.commitFormat)"
        let arguments = hasUpstream ? ["log", limit, format, "@{upstream}..HEAD"] : ["log", limit, format, "HEAD", "--not", "--remotes"]
        return await output(arguments, path: path).map(GitQueryParser.parseCommits) ?? []
    }

    public func resetImpact(path: String, target: String) async -> ResetImpact {
        let files =
            await output(["diff", "--name-only", "-z", "--ignore-submodules=all", "HEAD", "--"], path: path).map(GitQueryParser.parsePaths) ?? []
        let commits = await leavingCommits(path: path, target: target)
        return ResetImpact(uncommittedFiles: files, leavingCommits: commits)
    }

    public func leavingCommits(path: String, target: String) async -> [CommitSummary] {
        guard GitRefValidator.isValidResetTarget(target) else { return [] }
        let arguments = ["log", "--format=\(GitQueryParser.commitFormat)", "--end-of-options", "\(target)..HEAD"]
        return await output(arguments, path: path).map(GitQueryParser.parseCommits) ?? []
    }

    public func unmergedFiles(path: String) async -> [UnmergedFile] {
        await output(["ls-files", "-u", "-z"], path: path).map(GitQueryParser.parseUnmerged) ?? []
    }

    public func branchName(pointingAt hash: String, path: String) async -> String? {
        guard GitRefValidator.isValidCommitHash(hash) else { return nil }
        let arguments = ["for-each-ref", "--points-at", hash, "--format=%(refname:short)", "refs/heads", "refs/remotes"]
        return await output(arguments, path: path)?.split(whereSeparator: \.isNewline).first.map(String.init)
    }

    public func commit(named hash: String, path: String) async -> CommitSummary? {
        guard GitRefValidator.isValidCommitHash(hash) else { return nil }
        let arguments = ["log", "-n", "1", "--format=\(GitQueryParser.commitFormat)", hash, "--"]
        return await output(arguments, path: path).flatMap { GitQueryParser.parseCommits($0).first }
    }

    public func stageSize(path: String, stage: Int, file: String) async -> Int? {
        await output(["cat-file", "-s", ":\(stage):\(file)"], path: path).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    public func stageContents(path: String, stage: Int, file: String) async -> Data? {
        await successfulResult(["show", ":\(stage):\(file)"], path: path)?.standardOutputData
    }

    func output(_ arguments: [String], path: String) async -> String? {
        await successfulResult(arguments, path: path)?.standardOutput
    }

    private func successfulResult(_ arguments: [String], path: String) async -> CommandResult? {
        let request = GitInvocation.request(arguments, path: path)
        let runner = runner
        let result = try? await limiter.withPermit {
            try await runner.run(request)
        }
        guard let result, result.exitCode == 0 else { return nil }
        return result
    }
}
