import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct GitWriteTrustTests {
    private static let riskyKeys = ["core.hooksPath", "core.sshCommand", "filter.x.clean"]

    private func dirtyRepository(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try workspace.write("2\n", to: "a.txt", in: path)
        return path
    }

    @Test(arguments: riskyKeys) func aConfigAddedAfterTheScanRefusesEveryWrite(key: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await dirtyRepository(workspace)
        let repository = await workspace.repositoryModel(at: path)
        #expect(repository.trust == .trusted)
        try await workspace.git(["config", key, "/bin/false"], in: path)
        let log = RequestLog()
        let service = GitActionService(
            runnerFactory: { FakeLoggingRunner(log: log, base: IsolatedGitRunner(timeout: $0)) }, inheritedEnvironment: [:])
        let actions: [GitAction] = [
            .pull, .pullRebase, .stash(StashRequest()), .stashApply(index: 0), .stashPop(index: 0), .stashDrop(index: 0),
            .resetSoft(target: "HEAD"), .resetHard(target: "HEAD"), .continueOperation(.merge), .abortOperation(.rebase),
            .fetchOrigin, .switchToNewBranch(branch: "b", defaultBranch: "main"),
            .addWorktree(WorktreeRequest(branch: "c", path: workspace.directory("tree"), defaultBranch: "main")),
        ]
        for action in actions {
            guard case .refused = await service.perform(action, in: repository, confirmation: .abort) else {
                throw GitTestError(message: "\(action) ran")
            }
        }
        guard case .refused = await service.run(["add", "--", "a.txt"], path: path) else { throw GitTestError(message: "add ran") }
        #expect(log.subcommands.allSatisfy { ["config", "rev-parse", "ls-files"].contains($0) })
        #expect(try workspace.read("a.txt", in: path) == "2\n")
    }

    @Test func pushRefusesAfterARiskyConfigIsAdded() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let origin = try await workspace.makeBareOrigin()
        let path = try await dirtyRepository(workspace)
        try await workspace.git(["remote", "add", "origin", origin], in: path)
        try await workspace.git(["checkout", "-b", "feature/x"], in: path)
        let repository = await workspace.repositoryModel(at: path)
        try await workspace.git(["config", "core.sshCommand", "/bin/false"], in: path)
        guard case .refused = await workspace.service.perform(.pushToOrigin(branch: "feature/x"), in: repository) else {
            throw GitTestError(message: "push ran")
        }
        #expect(try await workspace.git(["branch", "--list"], in: origin).isEmpty)
    }

    @Test func onlyTheApprovedConfigMayWrite() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await dirtyRepository(workspace)
        try await workspace.git(["config", "core.sshCommand", "ssh"], in: path)
        let service = try await workspace.approvedService(for: path)
        #expect(await service.writeRefusal(path: path) == nil)
        try await workspace.git(["config", "core.sshCommand", "other"], in: path)
        #expect(await service.writeRefusal(path: path) != nil)
    }

    @Test func theConflictResolverDoesNotTouchFilesInAnUntrustedRepository() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await dirtyRepository(workspace)
        let repository = await workspace.repositoryModel(at: path)
        try await workspace.git(["config", "filter.x.clean", "cat"], in: path)
        let resolver = ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups)
        guard case .refused = await resolver.applyResult("new\n", file: UnmergedFile(path: "a.txt", kind: .bothModified), in: repository) else {
            throw GitTestError(message: "apply ran")
        }
        #expect(try workspace.read("a.txt", in: path) == "2\n")
    }

    @Test func aFailedProbeRefusesTheWrite() async {
        let log = RequestLog()
        let runner = FakeCommandRunner { request in
            log.record(request)
            return CommandResult(standardOutput: "", exitCode: 128)
        }
        let service = GitActionService(runnerFactory: { _ in runner }, inheritedEnvironment: [:])
        guard case .refused = await service.run(["stash", "push"], path: "/work/app") else {
            Issue.record("write ran")
            return
        }
        #expect(log.subcommands == ["config"])
    }
}

private struct FakeLoggingRunner: CommandRunner {
    let log: RequestLog
    let base: IsolatedGitRunner

    func run(_ request: CommandRequest) async throws -> CommandResult {
        log.record(request)
        return try await base.run(request)
    }
}
