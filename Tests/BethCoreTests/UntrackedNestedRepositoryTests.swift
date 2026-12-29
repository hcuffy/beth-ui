import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes, .serialized)
struct UntrackedNestedRepositoryTests {
    private static let guarded: [GitAction] = [
        .switchToNewBranch(branch: "n", defaultBranch: "main"), .stashApply(index: 0), .stashPop(index: 0), .pull, .pullRebase,
        .continueOperation(.merge), .abortOperation(.merge),
    ]

    private func refusal(_ action: GitAction, _ workspace: GitTestWorkspace, in path: String) async -> String? {
        let repository = await workspace.riskReader().read(path: path)
        guard case .refused(let message) = await workspace.service.perform(action, in: repository, confirmation: .abort) else { return nil }
        return message
    }

    private func refusals(_ actions: [GitAction], _ workspace: GitTestWorkspace, in path: String) async -> [(GitAction, String?)] {
        let repository = await workspace.riskReader().read(path: path)
        var messages: [(GitAction, String?)] = []
        for action in actions {
            guard case .refused(let message) = await workspace.service.perform(action, in: repository, confirmation: .abort) else {
                messages.append((action, nil))
                continue
            }
            messages.append((action, message))
        }
        return messages
    }

    private func nested(_ name: String, in path: String, _ workspace: GitTestWorkspace) async throws {
        try FileManager.default.createDirectory(atPath: path + "/" + name, withIntermediateDirectories: true)
        try await workspace.git(["init", "-b", "main"], in: path + "/" + name)
        try await workspace.git(["config", "filter.x.clean", "cat"], in: path + "/" + name)
    }

    @Test(arguments: ["sub", "a/b/c/deep", "ignored/sub", "tracked"])
    func aRiskyNestedRepositoryOnDiskRefusesTheAction(name: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.commit("Tracked", file: "tracked/file", text: "x\n", in: path)
        try workspace.write("ignored/\n", to: ".gitignore", in: path)
        try await nested(name, in: path, workspace)
        for (action, message) in await refusals(Self.guarded, workspace, in: path) {
            #expect(message?.contains("\(name): filter.x.clean") == true, "\(action) \(message ?? "ran")")
        }
    }

    @Test func aNestedRepositoryThatCannotBeInspectedRefusesTheAction() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["init", "-b", "main", "sub"], in: path)
        try FileManager.default.removeItem(atPath: path + "/sub/.git/hooks")
        try FileManager.default.createDirectory(atPath: path + "/sub/.git/hooks", withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o311], ofItemAtPath: path + "/sub/.git/hooks")
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path + "/sub/.git/hooks") }
        #expect(await refusal(.pull, workspace, in: path)?.contains("hooks folder") == true)
    }

    @Test func cleanNestedRepositoriesAndFoldersDoNotRefuse() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["init", "-b", "main", "clean"], in: path)
        try await workspace.git(["config", "core.fsmonitor", "false"], in: path + "/clean")
        try workspace.write("x\n", to: "plain/folder/file", in: path)
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        #expect(await refusal(.switchToNewBranch(branch: "n", defaultBranch: "main"), workspace, in: path) == nil)
    }

    @Test(arguments: ["outer/inner", "ignored/outer/a/inner", "outer/middle/inner"])
    func aRiskyRepositoryInsideAnUntrackedOneRefusesThePull(name: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try workspace.write("ignored/\n", to: ".gitignore", in: path)
        let outer = name.hasPrefix("ignored/") ? "ignored/outer" : "outer"
        try await workspace.git(["init", "-b", "main", outer], in: path)
        if name.contains("middle") { try await workspace.git(["init", "-b", "main", "outer/middle"], in: path) }
        try await nested(name, in: path, workspace)
        for (action, message) in await refusals([.pull, .pullRebase], workspace, in: path) {
            #expect(message?.contains("\(name): filter.x.clean") == true, "\(action) \(message ?? "ran")")
        }
    }

    @Test(arguments: ["outer", "outer/dir"])
    func anUnreadableFolderRefusesThePull(folder: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["init", "-b", "main", "outer"], in: path)
        try await nested("outer/dir/inner", in: path, workspace)
        try FileManager.default.setAttributes([.posixPermissions: 0o311], ofItemAtPath: path + "/" + folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path + "/" + folder) }
        for (action, message) in await refusals([.pull, .pullRebase], workspace, in: path) {
            #expect(message?.contains("Permission denied") == true, "\(action) \(message ?? "ran")")
        }
    }

    @Test func aRepositoryTrackedAsAFileRefusesThePull() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["init", "-b", "main", "outer"], in: path)
        try await nested("outer/dir/inner", in: path, workspace)
        let blob = String(repeating: "1", count: 40)
        try await workspace.git(["update-index", "--add", "--cacheinfo", "100644,\(blob),dir/inner"], in: path + "/outer")
        for (action, message) in await refusals([.pull, .pullRebase], workspace, in: path) {
            #expect(message?.contains("outer/dir/inner: filter.x.clean") == true, "\(action) \(message ?? "ran")")
        }
    }

    @Test func aTrackedLinkAndAnApprovedSubmoduleDoNotRefuse() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let library = try await workspace.committedRepository("library")
        try await workspace.git(["config", "filter.x.clean", "cat"], in: library)
        let path = try await workspace.committedRepository()
        try FileManager.default.createSymbolicLink(atPath: path + "/link", withDestinationPath: library)
        try await workspace.git(["add", "link"], in: path)
        try await workspace.git(["-c", "protocol.file.allow=always", "submodule", "add", library, "sub"], in: path)
        try await workspace.git(["commit", "-m", "Add"], in: path)
        try await workspace.git(["config", "filter.x.clean", "cat"], in: path + "/sub")
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        let service = try await workspace.approvedService(for: path)
        let repository = await workspace.riskReader().read(path: path).withTrust(.approved)
        let outcome = await service.perform(.switchToNewBranch(branch: "n", defaultBranch: "main"), in: repository)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
    }

    @Test(arguments: [(8, false), (9, true)])
    func untrackedNestingPastTheLimitFailsClosed(levels: Int, isRefused: Bool) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        for level in 1...levels {
            try await workspace.git(["init", "-b", "main", Array(repeating: "r", count: level).joined(separator: "/")], in: path)
        }
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        let message = await refusal(.switchToNewBranch(branch: "n", defaultBranch: "main"), workspace, in: path)
        #expect((message?.contains("too deep") == true) == isRefused, "\(message ?? "ran")")
        #expect((message == nil) != isRefused, "\(message ?? "ran")")
    }

    @Test func aFailedListingInsideAnUntrackedRepositoryFailsClosed() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try await workspace.git(["init", "-b", "main", "outer"], in: path)
        let runner = IsolatedGitRunner(timeout: 60)
        let inspector = RepositoryRiskInspector { request in
            guard request.workingDirectory?.hasSuffix("/outer") == true, request.arguments.contains("--others") else {
                return try await runner.run(request)
            }
            return try await runner.run(GitInvocation.request(["ls-files", "--no-such-option"], path: path))
        }
        await #expect(throws: GitReadError.self) { _ = try await inspector.incomingRisk(path: path, revisions: []) }
    }

    @Test func cleanPackageCheckoutsDoNotRefuse() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.committedRepository()
        try workspace.write(".build/\n", to: ".gitignore", in: path)
        for name in [".build/checkouts/package", ".build/checkouts/package/vendor/inner"] {
            try await workspace.git(["init", "-b", "main", name], in: path)
            try await workspace.git(["config", "core.fsmonitor", "false"], in: path + "/" + name)
        }
        try await workspace.git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: path)
        #expect(await refusal(.switchToNewBranch(branch: "n", defaultBranch: "main"), workspace, in: path) == nil)
    }

    private func dangling(_ workspace: GitTestWorkspace, format: String) async throws -> (path: String, commit: String) {
        let path = workspace.directory("work")
        try await workspace.git(["init", "-b", "main", "--ref-format=\(format)", path], in: workspace.root.path)
        try await workspace.commit("Initial", file: "a.txt", text: "a\n", in: path)
        let commit = try await workspace.git(["rev-parse", "HEAD"], in: path).trimmingCharacters(in: .whitespacesAndNewlines)
        return (path, commit)
    }

    @Test(arguments: ["files", "reftable"])
    func aMergeAutostashStoredAsARefIsFound(format: String) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let (path, commit) = try await dangling(workspace, format: format)
        if format == "files" {
            try workspace.write("\(commit) MERGE_AUTOSTASH\n", to: ".git/packed-refs", in: path)
        } else {
            try await workspace.git(["update-ref", "MERGE_AUTOSTASH", commit], in: path)
        }
        #expect(!FileManager.default.fileExists(atPath: path + "/.git/MERGE_AUTOSTASH"))
        for action in [GitAction.continueOperation(.merge), .abortOperation(.merge)] {
            let revisions = try await workspace.service.stateRevisions(for: action, path: path)
            #expect(revisions == [commit, commit + "^2", commit + "^3"])
        }
    }

    private func revertOfAMerge(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.committedRepository()
        let library = try await workspace.committedRepository("library")
        let linked = try await workspace.git(["rev-parse", "HEAD"], in: library).trimmingCharacters(in: .whitespacesAndNewlines)
        try await workspace.git(["checkout", "-b", "side"], in: path)
        try await workspace.git(["update-index", "--add", "--cacheinfo", "160000,\(linked),sub"], in: path)
        try await workspace.git(["commit", "-m", "Link"], in: path)
        try await workspace.git(["checkout", "-b", "first", "main"], in: path)
        try await workspace.commit("Change", file: "a.txt", text: "first\n", in: path)
        try await workspace.git(["merge", "--no-ff", "-m", "Merge", "side"], in: path)
        try await workspace.git(["rm", "--cached", "sub"], in: path)
        try await workspace.commit("Unlink", file: "a.txt", text: "later\n", in: path)
        try await workspace.git(["revert", "--no-edit", "-m", "2", "HEAD~1", "HEAD"], in: path, allowFailure: true)
        return path
    }

    @Test func aRevertWithAMainlineIsNotContinued() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await revertOfAMerge(workspace)
        #expect(try workspace.read(".git/sequencer/opts", in: path).contains("mainline = 2"))
        await #expect(throws: GitRefusal.self) {
            _ = try await workspace.service.stateRevisions(for: .continueOperation(.revert), path: path)
        }
        #expect(await refusal(.continueOperation(.revert), workspace, in: path)?.contains("mainline") == true)
    }
}
