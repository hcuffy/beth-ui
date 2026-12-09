import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct GitPushRemoteTests {
    private func repository(_ workspace: GitTestWorkspace, remoteName: String) async throws -> (origin: String, path: String) {
        let origin = try await workspace.makeBareOrigin()
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Initial", file: "a.txt", text: "a\n", in: path)
        try await workspace.git(["remote", "add", remoteName, origin], in: path)
        return (origin, path)
    }

    @Test func argumentsUseTheGivenRemoteAndKeepOriginAsDefault() throws {
        let action = GitAction.pushToOrigin(branch: "feature/x")
        #expect(try action.arguments() == ["push", "-u", "origin", "refs/heads/feature/x:refs/heads/feature/x"])
        #expect(try action.arguments(pushRemote: "upstream") == ["push", "-u", "upstream", "refs/heads/feature/x:refs/heads/feature/x"])
        #expect(throws: GitActionError.invalidRemote("--force")) { try action.arguments(pushRemote: "--force") }
    }

    @Test func aFeatureBranchIsPushedToTheOnlyRemote() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (origin, path) = try await repository(workspace, remoteName: "upstream")
        try await workspace.git(["checkout", "-b", "feature/x"], in: path)
        let repo = await workspace.repositoryModel(at: path)
        let outcome = await workspace.guardedService().perform(.pushToOrigin(branch: "feature/x"), in: repo)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try await workspace.git(["branch", "--list", "feature/x"], in: origin).contains("feature/x"))
    }

    @Test func aProtectedBranchIsStillRefusedOnANonOriginRemote() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (origin, path) = try await repository(workspace, remoteName: "upstream")
        let repo = await workspace.repositoryModel(at: path)
        let outcome = await workspace.guardedService().perform(.pushToOrigin(branch: "main"), in: repo)
        #expect(outcome == .refused(GitPushPolicy.message(for: "main")))
        #expect(try await workspace.git(["branch", "--list"], in: origin).isEmpty)
    }

    @Test func theRemoteDefaultBranchOfANonOriginRemoteIsProtected() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (_, path) = try await repository(workspace, remoteName: "upstream")
        try await workspace.git(["checkout", "-b", "release"], in: path)
        try await workspace.git(["push", "-u", "upstream", "release"], in: path)
        try await workspace.git(["remote", "set-head", "upstream", "release"], in: path)
        let repo = await workspace.repositoryModel(at: path)
        let outcome = await workspace.guardedService(protectedBranches: []).perform(.pushToOrigin(branch: "release"), in: repo)
        #expect(outcome == .refused(GitPushPolicy.message(for: "release")))
    }

    @Test func severalRemotesWithoutAnUpstreamOrOriginAreRefused() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (origin, path) = try await repository(workspace, remoteName: "first")
        try await workspace.git(["remote", "add", "second", origin], in: path)
        try await workspace.git(["checkout", "-b", "feature/x"], in: path)
        let repo = await workspace.repositoryModel(at: path)
        let outcome = await workspace.guardedService().perform(.pushToOrigin(branch: "feature/x"), in: repo)
        #expect(outcome == .refused(GitRemoteError.ambiguousRemote(["first", "second"]).message))
    }
}
