import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct GitStartActionTests {
    @Test func fetchAndSwitchArguments() throws {
        #expect(try GitAction.fetchOrigin.arguments() == ["fetch", "origin", "--prune"])
        #expect(GitAction.fetchOrigin.usesNetwork)
        let action = GitAction.switchToNewBranch(branch: "feature/abc-1", defaultBranch: "main")
        #expect(try action.arguments() == ["switch", "--quiet", "--no-track", "-c", "feature/abc-1", "--end-of-options", "origin/main"])
        #expect(!action.usesNetwork)
    }

    @Test func otherRemotesAreUsedInArguments() throws {
        #expect(try GitAction.fetchRemote("upstream").arguments() == ["fetch", "upstream", "--prune"])
        let action = GitAction.switchToNewBranch(branch: "feature/abc-1", defaultBranch: "trunk", remote: "upstream")
        #expect(try action.arguments() == ["switch", "--quiet", "--no-track", "-c", "feature/abc-1", "--end-of-options", "upstream/trunk"])
        let worktree = WorktreeRequest(branch: "fix/a", path: "/work/app-worktrees/fix-a", defaultBranch: "trunk", remote: "upstream")
        #expect(try GitAction.addWorktree(worktree).arguments().last == "upstream/trunk")
    }

    @Test func hostileRemoteNamesAreRefused() {
        for hostile in ["--upload-pack=x", "-x", "a b", "a..b", "", "x;y"] {
            #expect(throws: GitActionError.invalidRemote(hostile)) { try GitAction.fetchRemote(hostile).arguments() }
            #expect(throws: GitActionError.invalidRemote(hostile)) {
                try GitAction.switchToNewBranch(branch: "ok", defaultBranch: "main", remote: hostile).arguments()
            }
        }
    }

    @Test func worktreeArguments() throws {
        let action = GitAction.addWorktree(WorktreeRequest(branch: "fix/abc-2", path: "/work/app-worktrees/fix-abc-2", defaultBranch: "develop"))
        #expect(
            try action.arguments() == [
                "worktree", "add", "--no-track", "-b", "fix/abc-2", "--end-of-options", "/work/app-worktrees/fix-abc-2", "origin/develop",
            ])
    }

    @Test func hostileNamesAndPathsAreRefused() {
        for hostile in ["--force", "-x", "a b", "a..b", "x;y y", ""] {
            #expect(throws: GitActionError.invalidBranch(hostile)) {
                try GitAction.switchToNewBranch(branch: hostile, defaultBranch: "main").arguments()
            }
            #expect(throws: GitActionError.invalidBranch(hostile)) {
                try GitAction.switchToNewBranch(branch: "ok", defaultBranch: hostile).arguments()
            }
        }
        let relative = WorktreeRequest(branch: "ok", path: "-evil", defaultBranch: "main")
        #expect(throws: GitActionError.invalidTarget("-evil")) { try GitAction.addWorktree(relative).arguments() }
    }

    @Test func untrustedRepositoriesRefuseStartActions() async {
        let repository = GitRepository(path: "/work/app", branches: [])
        let outcome = await GitActionService().perform(.fetchOrigin, in: repository)
        #expect(outcome == .refused("Approve this repository first to run git actions."))
    }

    private func clonedPair(_ workspace: GitTestWorkspace) async throws -> String {
        let origin = try await workspace.makeBareOrigin()
        let seed = try await workspace.makeRepository("seed")
        try await workspace.commit("One", file: "a.txt", text: "one\n", in: seed)
        try await workspace.git(["remote", "add", "origin", origin], in: seed)
        try await workspace.git(["push", "-u", "origin", "main"], in: seed)
        let work = workspace.directory("work")
        try await workspace.git(["clone", origin, work], in: workspace.root.path)
        return work
    }

    @Test func queriesReadOriginAndDefaultBranch() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let work = try await clonedPair(workspace)
        #expect(await workspace.queries.originUrl(path: work) == workspace.directory("origin.git"))
        #expect(await workspace.queries.defaultRemoteBranch(path: work) == "main")
        try await workspace.git(["remote", "set-head", "origin", "--delete"], in: work)
        #expect(await workspace.queries.defaultRemoteBranch(path: work) == "main")
        try await workspace.git(["remote", "remove", "origin"], in: work)
        #expect(await workspace.queries.originUrl(path: work) == nil)
        #expect(await workspace.queries.defaultRemoteBranch(path: work) == nil)
    }

    @Test func fallbackDefaultBranchFindsMaster() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let work = try await clonedPair(workspace)
        try await workspace.git(["remote", "set-head", "origin", "--delete"], in: work)
        try await workspace.git(["update-ref", "refs/remotes/origin/master", "refs/remotes/origin/main"], in: work)
        try await workspace.git(["update-ref", "-d", "refs/remotes/origin/main"], in: work)
        #expect(await workspace.queries.defaultRemoteBranch(path: work) == "master")
    }

    @Test func realGitCreatesBranchFromOriginWithoutTracking() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let work = try await clonedPair(workspace)
        let repository = await workspace.repositoryModel(at: work)
        let fetched = await workspace.service.perform(.fetchOrigin, in: repository)
        guard case .succeeded = fetched else { throw GitTestError(message: "\(fetched)") }
        let created = await workspace.service.perform(.switchToNewBranch(branch: "feature/abc-1-add", defaultBranch: "main"), in: repository)
        guard case .succeeded = created else { throw GitTestError(message: "\(created)") }
        #expect(
            try await workspace.git(["branch", "--show-current"], in: work).trimmingCharacters(in: .whitespacesAndNewlines) == "feature/abc-1-add")
        #expect(try await workspace.git(["config", "--get", "branch.feature/abc-1-add.remote"], in: work, allowFailure: true).isEmpty)
    }

    @Test func realGitAddsASiblingWorktree() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let work = try await clonedPair(workspace)
        let repository = await workspace.repositoryModel(at: work)
        let path = StartTaskWorktreePath.path(repositoryPath: work, branch: "feature/abc-1-add")
        let request = WorktreeRequest(branch: "feature/abc-1-add", path: path, defaultBranch: "main")
        let outcome = await workspace.service.perform(.addWorktree(request), in: repository)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(FileManager.default.fileExists(atPath: path + "/a.txt"))
        #expect(
            try await workspace.git(["branch", "--show-current"], in: path).trimmingCharacters(in: .whitespacesAndNewlines) == "feature/abc-1-add")
    }
}
