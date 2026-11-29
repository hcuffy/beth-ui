import Foundation

public struct GitRepositoryReader: Sendable {
    private let runner: any CommandRunner
    private let approvals: any RepositoryApprovals
    private let limiter: AsyncSemaphore

    public init(runner: any CommandRunner, approvals: any RepositoryApprovals = NoRepositoryApprovals(), limiter: AsyncSemaphore = .git) {
        self.runner = runner
        self.approvals = approvals
        self.limiter = limiter
    }

    public func approve(path: String) async {
        guard let probe = try? await configProbe(path: path) else { return }
        approvals.approve(path: path, fingerprint: probe.fingerprint)
    }

    public func revoke(path: String) {
        approvals.revoke(path: path)
    }

    public func read(path: String) async -> GitRepository {
        do {
            var trust = RepositoryTrust.trusted
            if let probe = try await configProbe(path: path) {
                guard approvals.isApproved(path: path, fingerprint: probe.fingerprint) else {
                    return try await readBranchesOnly(path: path)
                }
                trust = .approved
            }
            async let status = runGit(GitInvocation.statusArguments, path: path)
            async let branches = runGit(["for-each-ref", "--format=\(GitOutputParser.branchFormat)", "refs/heads"], path: path)
            async let worktrees = runGit(["worktree", "list", "--porcelain"], path: path)
            let listings = try await GitRepositoryListings(
                branches: GitOutputParser.sortedBranches(GitOutputParser.parseBranches(branches)),
                worktrees: GitOutputParser.parseWorktrees(worktrees)
            )
            return try await GitRepository(path: path, status: GitOutputParser.parseStatus(status), listings: listings).withTrust(trust)
        } catch {
            return GitRepository(path: path, errorMessage: Self.message(for: error))
        }
    }

    private func configProbe(path: String) async throws -> GitConfigProbe? {
        let request = GitInvocation.request(GitInvocation.configProbeArguments, path: path)
        return try GitInvocation.configProbe(from: await execute(request))
    }

    private func readBranchesOnly(path: String) async throws -> GitRepository {
        let output = try await runGit(["for-each-ref", "--format=\(GitOutputParser.branchFormat)", "refs/heads"], path: path)
        return GitRepository(path: path, branches: GitOutputParser.sortedBranches(GitOutputParser.parseBranches(output)))
    }

    private func runGit(_ arguments: [String], path: String) async throws -> String {
        let result = try await execute(GitInvocation.request(arguments, path: path))
        guard result.exitCode == 0 else {
            let detail = result.standardError.trimmingCharacters(in: .whitespacesAndNewlines)
            throw GitReadError.commandFailed(detail.isEmpty ? "git exited with code \(result.exitCode)" : detail)
        }
        return result.standardOutput
    }

    private func execute(_ request: CommandRequest) async throws -> CommandResult {
        let runner = runner
        return try await limiter.withPermit {
            try Task.checkCancellation()
            return try await runner.run(request)
        }
    }

    private static func message(for error: Error) -> String {
        switch error {
        case GitReadError.commandFailed(let detail): detail
        case CommandRunnerError.timedOut: "git did not answer in time"
        case CommandRunnerError.launchFailed(let detail): detail
        default: error.localizedDescription
        }
    }
}
