import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct GitConfirmedPushTests {
    private struct Fixture {
        let origin: String
        let path: String
        let store: GitActionsStore
    }

    private func fixture(_ workspace: GitTestWorkspace, remote: String, upstream: String?) async throws -> Fixture {
        let origin = try await workspace.makeBareOrigin()
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Initial", file: "a.txt", text: "a\n", in: path)
        try await workspace.git(["remote", "add", remote, origin], in: path)
        try await workspace.git(["checkout", "-b", "feature/x"], in: path)
        if let upstream {
            try await workspace.git(["push", "-u", remote, "feature/x:\(upstream)"], in: path)
            try await workspace.commit("Second", file: "a.txt", text: "b\n", in: path)
        }
        let store = GitActionsStore(service: workspace.guardedService(), queries: workspace.queries, onChanged: { _ in })
        return Fixture(origin: origin, path: path, store: store)
    }

    private func preview(_ fixture: Fixture, _ workspace: GitTestWorkspace) async throws -> (PushPreview, GitRepository) {
        let repository = await workspace.repositoryModel(at: fixture.path)
        await fixture.store.presentPush(for: repository)
        guard case .push(let preview) = fixture.store.sheet else { throw GitTestError(message: "\(String(describing: fixture.store.report))") }
        return (preview, repository)
    }

    private func subjects(_ branch: String, _ workspace: GitTestWorkspace, _ fixture: Fixture) async throws -> String {
        try await workspace.git(["log", "--format=%s", "-n", "1", "refs/heads/\(branch)"], in: fixture.origin, allowFailure: true)
    }

    @Test func aBranchWithoutUpstreamShowsAndPushesToItsNonOriginRemote() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace, remote: "upstream", upstream: nil)
        let (preview, repository) = try await preview(fixture, workspace)
        #expect(preview.destination == "upstream/feature/x")
        await fixture.store.confirmPush(preview, in: repository)
        #expect(try await subjects("feature/x", workspace, fixture) == "Initial\n")
    }

    @Test func anUpstreamWithAnotherNameIsShownAndPushed() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace, remote: "upstream", upstream: "review/x")
        let (preview, repository) = try await preview(fixture, workspace)
        #expect(preview.destination == "upstream/review/x")
        await fixture.store.confirmPush(preview, in: repository)
        #expect(try await subjects("review/x", workspace, fixture) == "Second\n")
    }

    @Test(arguments: [
        ["config", "branch.feature/x.merge", "refs/heads/other"], ["config", "branch.feature/x.remote", "mirror"], ["checkout", "-b", "y"],
        ["config", "remote.upstream.pushurl", "/elsewhere.git"],
    ])
    func driftAfterTheSheetRefusesThePush(change: [String]) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace, remote: "upstream", upstream: "review/x")
        try await workspace.git(["remote", "add", "mirror", fixture.origin], in: fixture.path)
        let (preview, repository) = try await preview(fixture, workspace)
        try await workspace.git(change, in: fixture.path)
        if change.first == "checkout" { try await workspace.git(["config", "branch.y.remote", "upstream"], in: fixture.path) }
        if change.first == "checkout" { try await workspace.git(["config", "branch.y.merge", "refs/heads/review/x"], in: fixture.path) }
        await fixture.store.confirmPush(preview, in: repository)
        #expect(fixture.store.report?.outcome == .refused(GitPushTargetError.targetChanged.message))
        #expect(try await subjects("review/x", workspace, fixture) == "Initial\n")
        #expect(try await workspace.git(["branch", "--list", "other"], in: fixture.origin).isEmpty)
    }

    @Test func pushToOriginOfABranchThatIsNotCheckedOutIsRefused() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace, remote: "upstream", upstream: nil)
        let repository = await workspace.repositoryModel(at: fixture.path)
        try await workspace.git(["checkout", "-b", "y"], in: fixture.path)
        let outcome = await workspace.guardedService().perform(.pushToOrigin(branch: "feature/x"), in: repository)
        #expect(outcome == .refused(GitPushTargetError.targetChanged.message))
        #expect(try await workspace.git(["branch", "--list"], in: fixture.origin).isEmpty)
    }

    @Test func aBranchSwitchRefusesPushToOrigin() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace, remote: "upstream", upstream: nil)
        let (preview, repository) = try await preview(fixture, workspace)
        try await workspace.git(["checkout", "-b", "y"], in: fixture.path)
        await fixture.store.confirmPush(preview, in: repository)
        #expect(fixture.store.report?.outcome == .refused(GitPushTargetError.targetChanged.message))
        #expect(try await workspace.git(["branch", "--list"], in: fixture.origin).isEmpty)
    }
}
