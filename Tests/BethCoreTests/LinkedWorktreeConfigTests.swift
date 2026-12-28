import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
struct LinkedWorktreeConfigTests {
    @Test func aLinkedWorktreeOfAnApprovedRepositoryDoesNotRefuse() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["config", "core.sshCommand", "ssh"], in: path)
        try workspace.write("[filter \"y\"]\n\tclean = cat\n", to: ".git/shared", in: path)
        try await workspace.git(["config", "include.path", "shared"], in: path)
        try await workspace.git(["worktree", "add", "-b", "other", path + "/linked"], in: path)
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        let service = try await workspace.approvedService(for: path)
        let repository = await workspace.riskReader().read(path: path).withTrust(.approved)
        let outcome = await service.perform(.switchToNewBranch(branch: "n", defaultBranch: "main"), in: repository)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
    }

    @Test func configThatOnlyALinkedWorktreeLoadsRefusesTheAction() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try workspace.write("[filter \"x\"]\n\tclean = cat\n", to: ".git/extra", in: path)
        try await workspace.git(["config", "includeIf.gitdir:**/worktrees/linked.path", "extra"], in: path)
        try await workspace.git(["worktree", "add", "-b", "other", path + "/linked"], in: path)
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        let service = try await workspace.approvedService(for: path)
        let repository = await workspace.riskReader().read(path: path).withTrust(.approved)
        let outcome = await service.perform(.switchToNewBranch(branch: "n", defaultBranch: "main"), in: repository)
        guard case .refused(let message) = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(message.contains("linked: filter.x.clean"), "\(message)")
        #expect(!message.contains("includeif"), "\(message)")
    }

    @Test func aWorktreeThatRepeatsAnOverriddenValueRefusesTheAction() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["config", "--add", "filter.x.clean", "cat"], in: path)
        try await workspace.git(["config", "--add", "filter.x.clean", "tee"], in: path)
        try workspace.write("[filter \"x\"]\n\tclean = cat\n", to: ".git/extra", in: path)
        try await workspace.git(["config", "includeIf.gitdir:**/worktrees/linked.path", "extra"], in: path)
        try await workspace.git(["worktree", "add", "-b", "other", path + "/linked"], in: path)
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        let service = try await workspace.approvedService(for: path)
        let repository = await workspace.riskReader().read(path: path).withTrust(.approved)
        let outcome = await service.perform(.switchToNewBranch(branch: "n", defaultBranch: "main"), in: repository)
        guard case .refused(let message) = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(message.contains("linked: filter.x.clean"), "\(message)")
    }
}
