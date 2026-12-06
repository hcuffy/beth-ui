import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct GitPushPolicyTests {
    private func prepared(_ workspace: GitTestWorkspace) async throws -> (origin: String, path: String) {
        let origin = try await workspace.makeBareOrigin()
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Initial", file: "a.txt", text: "a\n", in: path)
        try await workspace.git(["remote", "add", "origin", origin], in: path)
        return (origin, path)
    }

    @Test func defaultsAndMessage() {
        #expect(GitPushPolicy.defaultProtectedBranches == ["main", "master", "trunk", "develop"])
        #expect(GitPushPolicy.message(for: "main") == "Pushing to main is blocked in Beth. Open a pull request instead.")
        #expect(GitPushPolicy.branchName(fromRemoteReference: "origin/release/1") == "release/1")
        #expect(GitPushPolicy.branchName(fromRemoteReference: "main") == nil)
    }

    @Test func pushToOriginOfMainIsRefusedAndNothingIsPushed() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (origin, path) = try await prepared(workspace)
        let repository = await workspace.repositoryModel(at: path)
        let outcome = await workspace.guardedService().perform(.pushToOrigin(branch: "main"), in: repository)
        #expect(outcome == .refused("Pushing to main is blocked in Beth. Open a pull request instead."))
        #expect(try await workspace.git(["branch", "--list"], in: origin).isEmpty)
    }

    @Test func pushOfTheCurrentProtectedBranchWithUpstreamIsRefused() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (_, path) = try await prepared(workspace)
        try await workspace.git(["push", "-u", "origin", "main"], in: path)
        try await workspace.commit("Second", file: "a.txt", text: "b\n", in: path)
        let repository = await workspace.repositoryModel(at: path)
        let outcome = await workspace.guardedService().perform(.push, in: repository)
        #expect(outcome == .refused(GitPushPolicy.message(for: "main")))
    }

    @Test func featureBranchesCanBePushed() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (origin, path) = try await prepared(workspace)
        try await workspace.git(["checkout", "-b", "feature/x"], in: path)
        let repository = await workspace.repositoryModel(at: path)
        let outcome = await workspace.guardedService().perform(.pushToOrigin(branch: "feature/x"), in: repository)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try await workspace.git(["branch", "--list", "feature/x"], in: origin).contains("feature/x"))
    }

    @Test func theRemoteDefaultBranchIsProtectedEvenWhenNotListed() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (_, path) = try await prepared(workspace)
        try await workspace.git(["checkout", "-b", "release"], in: path)
        try await workspace.git(["push", "-u", "origin", "release"], in: path)
        try await workspace.git(["remote", "set-head", "origin", "release"], in: path)
        try await workspace.commit("Second", file: "a.txt", text: "b\n", in: path)
        let repository = await workspace.repositoryModel(at: path)
        let outcome = await workspace.guardedService().perform(.push, in: repository)
        #expect(outcome == .refused(GitPushPolicy.message(for: "release")))
    }

    @Test func theProtectedListIsEditable() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (_, path) = try await prepared(workspace)
        let repository = await workspace.repositoryModel(at: path)
        let allowed = await workspace.guardedService(protectedBranches: ["other"]).perform(.pushToOrigin(branch: "main"), in: repository)
        guard case .succeeded = allowed else { throw GitTestError(message: "\(allowed)") }
        let blocked = await workspace.guardedService(protectedBranches: ["other"]).perform(.pushToOrigin(branch: "other"), in: repository)
        #expect(blocked == .refused(GitPushPolicy.message(for: "other")))
    }

    @MainActor
    @Test func settingsStoreAndValidateTheList() throws {
        let suite = "beth.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(userDefaults: defaults)
        #expect(settings.protectedBranches == GitPushPolicy.defaultProtectedBranches)
        #expect(settings.addProtectedBranch("release/1") && !settings.addProtectedBranch("release/1") && !settings.addProtectedBranch("--bad"))
        settings.removeProtectedBranch("trunk")
        #expect(AppSettings(userDefaults: defaults).protectedBranches == ["main", "master", "develop", "release/1"])
        settings.resetProtectedBranches()
        #expect(AppSettings(userDefaults: defaults).protectedBranches == GitPushPolicy.defaultProtectedBranches)
    }
}
