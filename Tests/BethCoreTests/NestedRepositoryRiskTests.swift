import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct NestedRepositoryRiskTests {
    private func repositoryWithSubmodule(_ workspace: GitTestWorkspace) async throws -> String {
        let library = try await workspace.committedRepository("library")
        let path = try await workspace.committedRepository()
        try await workspace.git(["-c", "protocol.file.allow=always", "submodule", "add", library, "sub"], in: path)
        try await workspace.git(["commit", "-m", "Add submodule"], in: path)
        return path
    }

    @Test func anOrdinarySubmoduleStaysTrusted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithSubmodule(workspace)
        #expect(await workspace.riskReader().risk(path: path) == nil)
    }

    @Test func aPlantedNestedFilterNeverRunsWithoutApproval() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithSubmodule(workspace)
        let repository = await workspace.riskReader().read(path: path)
        #expect(repository.trust == .trusted)
        let marker = workspace.directory("marker")
        let nested = path + "/sub"
        try await workspace.git(["config", "filter.x.clean", "touch '\(marker)'; cat"], in: nested)
        try workspace.write("*.txt filter=x\n", to: ".gitattributes", in: nested)
        try workspace.write("b\n", to: "a.txt", in: nested)
        try await workspace.git(["config", "submodule.sub.ignore", "none"], in: path, allowFailure: true)
        _ = await workspace.queries.resetImpact(path: path, target: "HEAD")
        #expect(!FileManager.default.fileExists(atPath: marker))
        for action in [GitAction.stash(StashRequest()), .resetHard(target: "HEAD")] {
            guard case .refused = await workspace.service.perform(action, in: repository, confirmation: .abort) else {
                throw GitTestError(message: "ran")
            }
        }
        #expect(!FileManager.default.fileExists(atPath: marker))
        let risk = try #require(await workspace.riskReader().risk(path: path))
        #expect(risk.findings.contains { $0.title == "sub: filter.x.clean" })
        try await workspace.git(["diff", "HEAD"], in: path)
        #expect(FileManager.default.fileExists(atPath: marker))
    }

    private func nest(_ workspace: GitTestWorkspace, levels: Int) async throws -> String {
        var child = try await workspace.committedRepository("level\(levels)")
        for level in stride(from: levels - 1, through: 0, by: -1) {
            let parent = try await workspace.committedRepository("level\(level)")
            try FileManager.default.moveItem(atPath: child, toPath: parent + "/sub")
            let commit = try await workspace.git(["rev-parse", "HEAD"], in: parent + "/sub").trimmingCharacters(in: .whitespacesAndNewlines)
            try await workspace.git(["update-index", "--add", "--cacheinfo", "160000,\(commit),sub"], in: parent)
            try await workspace.git(["commit", "-m", "Nest"], in: parent)
            child = parent
        }
        return child
    }

    @Test(arguments: [(8, false), (9, true)])
    func nestingPastTheLimitFailsClosed(levels: Int, isRefused: Bool) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await nest(workspace, levels: levels)
        let deepest = path + String(repeating: "/sub", count: levels)
        try await workspace.git(["config", "filter.x.clean", "cat"], in: deepest)
        let read = await workspace.riskReader().read(path: path)
        #expect((read.errorMessage?.contains("too deep") == true) == isRefused)
        #expect(read.errorMessage != nil || read.trust == .needsApproval)
        #expect(await workspace.service.writeRefusal(path: path) != nil)
    }

    @Test func aWorktreeHiddenBehindASymlinkStaysAFinding() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await repositoryWithSubmodule(workspace)
        let gitDirectory = path + "/.git/modules/sub"
        try FileManager.default.createDirectory(atPath: workspace.directory("elsewhere/a/b"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: gitDirectory + "/hop", withDestinationPath: workspace.directory("elsewhere/a/b"))
        try await workspace.git(["config", "-f", gitDirectory + "/config", "core.worktree", "hop/../.."], in: path)
        let risk = try #require(await workspace.riskReader().risk(path: path))
        #expect(risk.findings.map(\.title) == ["sub: core.worktree"])
    }

    private func untrackedNestedRepository(_ workspace: GitTestWorkspace, in path: String, marker: String) async throws {
        let nested = path + "/sub"
        try await workspace.git(["config", "filter.x.clean", "touch '\(marker)'; cat"], in: nested)
        try workspace.write("*.txt filter=x\n", to: ".gitattributes", in: nested)
        try await Task.sleep(for: .seconds(1.1))
        try workspace.write("b\n", to: "a.txt", in: nested)
    }

    private func gitlinkOnBranch(_ workspace: GitTestWorkspace) async throws -> String {
        let library = try await workspace.committedRepository("library")
        let path = try await workspace.committedRepository()
        try await workspace.git(["clone", library, "sub"], in: path)
        let commit = try await workspace.git(["rev-parse", "HEAD"], in: path + "/sub").trimmingCharacters(in: .whitespacesAndNewlines)
        try await workspace.git(["update-index", "--add", "--cacheinfo", "160000,\(commit),sub"], in: path)
        return path
    }

    @Test func switchingToABaseWithAGitlinkNeverRunsTheUntrackedFilter() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await gitlinkOnBranch(workspace)
        try await workspace.git(["commit", "-m", "Link"], in: path)
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        try await workspace.git(["reset", "--soft", "HEAD~1"], in: path)
        try await workspace.git(["update-index", "--force-remove", "sub"], in: path)
        let marker = workspace.directory("marker")
        try await untrackedNestedRepository(workspace, in: path, marker: marker)
        let repository = await workspace.riskReader().read(path: path)
        #expect(repository.trust == .trusted)
        let outcome = await workspace.service.perform(.switchToNewBranch(branch: "n", defaultBranch: "main"), in: repository)
        guard case .refused = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(!FileManager.default.fileExists(atPath: marker))
    }

    @Test(arguments: [GitAction.stashApply(index: 0), .stashPop(index: 0)])
    func applyingAStashWithAGitlinkNeverRunsTheUntrackedFilter(action: GitAction) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await gitlinkOnBranch(workspace)
        try workspace.write("z\n", to: "a.txt", in: path)
        try await workspace.git(["add", "a.txt"], in: path)
        try await workspace.git(["stash", "push"], in: path)
        try await workspace.git(["update-index", "--force-remove", "sub"], in: path)
        let marker = workspace.directory("marker")
        try await untrackedNestedRepository(workspace, in: path, marker: marker)
        let repository = await workspace.riskReader().read(path: path)
        #expect(repository.trust == .trusted)
        let outcome = await workspace.service.perform(action, in: repository, confirmation: .abort)
        guard case .refused = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(!FileManager.default.fileExists(atPath: marker))
    }
}

@Suite(.usesPipes)
struct UnusualRepositoryLayoutTests {
    @Test(arguments: ["/dev/null", "plain-file"])
    func aHooksPathThatIsNoFolderHasNoHooks(value: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try workspace.write("x\n", to: "plain-file", in: path)
        try await workspace.git(["config", "core.hooksPath", value], in: path)
        let risk = try #require(await workspace.riskReader().risk(path: path))
        #expect(risk.findings.map(\.title) == ["core.hookspath"])
        let service = try await workspace.approvedService(for: path)
        #expect(await service.writeRefusal(path: path) == nil)
    }

    @Test func aFileInPlaceOfTheHooksFolderStaysTrusted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try FileManager.default.removeItem(atPath: path + "/.git/hooks")
        try workspace.write("x\n", to: ".git/hooks", in: path)
        let read = await workspace.riskReader().read(path: path)
        #expect(read.trust == .trusted)
        #expect(read.errorMessage == nil)
    }

    @Test func aHookThatCannotBeFollowedFailsClosed() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        let hook = path + "/.git/hooks/post-checkout"
        try FileManager.default.createSymbolicLink(atPath: hook, withDestinationPath: hook)
        #expect(await workspace.riskReader().read(path: path).errorMessage?.contains("hook") == true)
    }

    @Test func aNestedRepositoryWithAMissingGitFolderIsNamed() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let library = try await workspace.committedRepository("library")
        let path = try await workspace.committedRepository()
        try await workspace.git(["-c", "protocol.file.allow=always", "submodule", "add", library, "vendor"], in: path)
        try FileManager.default.removeItem(atPath: path + "/.git/modules/vendor")
        let read = await workspace.riskReader().read(path: path)
        #expect(read.errorMessage?.contains("nested repository vendor") == true)
    }
}
