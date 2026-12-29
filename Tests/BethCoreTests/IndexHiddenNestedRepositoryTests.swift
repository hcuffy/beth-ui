import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
struct IndexHiddenNestedRepositoryTests {
    private let gitlink = String(repeating: "1", count: 40)

    private func hostile(_ name: String, in path: String, _ workspace: GitTestWorkspace) async throws {
        try FileManager.default.createDirectory(atPath: path + "/" + name, withIntermediateDirectories: true)
        try await workspace.git(["init", "-b", "main"], in: path + "/" + name)
        try await workspace.git(["config", "filter.x.clean", "cat"], in: path + "/" + name)
    }

    private func addSubmodule(to path: String, _ workspace: GitTestWorkspace) async throws {
        let library = try await workspace.committedRepository("library")
        try await workspace.git(["-c", "protocol.file.allow=always", "submodule", "add", library, "sub"], in: path)
        try await workspace.git(["commit", "-m", "Add submodule"], in: path)
    }

    private func outcome(_ action: GitAction, _ workspace: GitTestWorkspace, in path: String) async throws -> GitActionOutcome {
        let service = try await workspace.approvedService(for: path)
        let repository = await workspace.riskReader().read(path: path).withTrust(.approved)
        return await service.perform(action, in: repository, confirmation: .abort)
    }

    private func refusal(_ workspace: GitTestWorkspace, in path: String) async -> String {
        let repository = await workspace.riskReader().read(path: path).withTrust(.approved)
        guard case .refused(let message) = await workspace.service.perform(.pull, in: repository) else { return "ran" }
        return message
    }

    @Test func aRepositoryInsideACleanSubmoduleRefusesThePull() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await addSubmodule(to: path, workspace)
        try await hostile("sub/inner", in: path, workspace)
        let message = await refusal(workspace, in: path)
        #expect(message.contains("sub/inner: filter.x.clean"), "\(message)")
    }

    @Test func aRepositoryInsideAnEmptyGitlinkRefusesThePull() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["update-index", "--add", "--cacheinfo", "160000,\(gitlink),dir"], in: path)
        try await hostile("dir/inner", in: path, workspace)
        let message = await refusal(workspace, in: path)
        #expect(message.contains("dir/inner: filter.x.clean"), "\(message)")
    }

    @Test func aRepositoryHiddenByANestedGitlinkRefusesThePull() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["init", "-b", "main", "outer"], in: path)
        try await workspace.git(["update-index", "--add", "--cacheinfo", "160000,\(gitlink),dir"], in: path + "/outer")
        try await hostile("outer/dir/inner", in: path, workspace)
        let message = await refusal(workspace, in: path)
        #expect(message.contains("outer/dir/inner: filter.x.clean"), "\(message)")
    }

    private func riskySubmodule(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.committedRepository()
        try await addSubmodule(to: path, workspace)
        try await workspace.git(["config", "filter.x.clean", "cat"], in: path + "/sub")
        try await workspace.git(["config", "filter.x.smudge", "cat"], in: path + "/sub")
        let hook = path + "/.git/modules/sub/hooks/pre-push"
        try workspace.write("#!/bin/sh\n", to: ".git/modules/sub/hooks/pre-push", in: path)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        return path
    }

    @Test func anApprovedSubmoduleWithSeveralFindingsDoesNotRefuse() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await riskySubmodule(workspace)
        let result = try await outcome(.switchToNewBranch(branch: "n", defaultBranch: "main"), workspace, in: path)
        guard case .succeeded = result else { throw GitTestError(message: "\(result)") }
    }

    @Test(arguments: ["sub/inner", "s\u{200B}ub"])
    func aNewRepositoryNextToAnApprovedSubmoduleIsRefused(name: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await riskySubmodule(workspace)
        try await hostile(name, in: path, workspace)
        let result = try await outcome(.switchToNewBranch(branch: "n", defaultBranch: "main"), workspace, in: path)
        guard case .refused(let message) = result else { throw GitTestError(message: "\(result)") }
        #expect(message.components(separatedBy: "filter.x.clean").count == 2, "\(message)")
    }

    @Test func aSparseIndexWithALeftoverFolderDoesNotRefuse() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.commit("Folder", file: "b/file", text: "b\n", in: path)
        try await workspace.git(["sparse-checkout", "set", "--cone", "--sparse-index", "a"], in: path)
        try workspace.write("x\n", to: "b/left", in: path)
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        let result = try await outcome(.switchToNewBranch(branch: "n", defaultBranch: "main"), workspace, in: path)
        guard case .succeeded = result else { throw GitTestError(message: "\(result)") }
    }
}
