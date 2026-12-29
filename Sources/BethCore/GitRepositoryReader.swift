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

    public func risk(path: String) async -> RepositoryRisk? {
        try? await inspector.inspect(path: path)
    }

    public func approve(path: String, fingerprint: String) async -> Bool {
        guard await risk(path: path)?.fingerprint == fingerprint else { return false }
        approvals.approve(path: path, fingerprint: fingerprint)
        return true
    }

    public func revoke(path: String) {
        approvals.revoke(path: path)
    }

    public func read(path: String) async -> GitRepository {
        do {
            var trust = RepositoryTrust.trusted
            if let risk = try await inspector.inspect(path: path) {
                guard approvals.isApproved(path: path, fingerprint: risk.fingerprint) else {
                    return try await readBranchesOnly(path: path)
                }
                trust = .approved
            }
            let outputs = try await readOutputs(path: path)
            let listings = GitRepositoryListings(
                branches: GitOutputParser.sortedBranches(GitOutputParser.parseBranches(outputs.branches)),
                worktrees: GitOutputParser.parseWorktrees(outputs.worktrees)
            )
            let repository = GitRepository(path: path, status: GitOutputParser.parseStatus(outputs.status), listings: listings)
            return repository.withTrust(trust).withOperation(RepositoryOperationDetector.detect(repositoryPath: path))
        } catch {
            return GitRepository(path: path, errorMessage: Self.message(for: error))
        }
    }

    private var inspector: RepositoryRiskInspector {
        RepositoryRiskInspector { try await execute($0) }
    }

    private enum Listing: Sendable {
        case status
        case branches
        case worktrees
    }

    private struct ListingOutputs {
        var status = ""
        var branches = ""
        var worktrees = ""
    }

    private func readOutputs(path: String) async throws -> ListingOutputs {
        try await withThrowingTaskGroup(of: (Listing, String).self) { group in
            group.addTask { (.status, try await runGit(GitInvocation.statusArguments, path: path)) }
            group.addTask {
                (.branches, try await runGit(["for-each-ref", "--format=\(GitOutputParser.branchFormat)", "refs/heads"], path: path))
            }
            group.addTask { (.worktrees, try await runGit(["worktree", "list", "--porcelain"], path: path)) }
            var outputs = ListingOutputs()
            for try await (listing, text) in group {
                switch listing {
                case .status: outputs.status = text
                case .branches: outputs.branches = text
                case .worktrees: outputs.worktrees = text
                }
            }
            return outputs
        }
    }

    private func readBranchesOnly(path: String) async throws -> GitRepository {
        let output = try await runGit(["for-each-ref", "--format=\(GitOutputParser.branchNameFormat)", "refs/heads"], path: path)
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
        case CommandRunnerError.outputTooLarge: "git printed more output than Beth reads"
        default: error.localizedDescription
        }
    }
}
