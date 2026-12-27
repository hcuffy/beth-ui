import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct GitResetSnapshotTests {
    private struct Fixture {
        let path: String
        let repository: GitRepository
        let store: GitActionsStore
        let model: GitResetModel
    }

    private func fixture(_ workspace: GitTestWorkspace) async throws -> Fixture {
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try await workspace.commit("Two", file: "b.txt", text: "2\n", in: path)
        try workspace.write("dirty\n", to: "a.txt", in: path)
        let repository = await workspace.repositoryModel(at: path)
        let store = GitActionsStore(service: workspace.service, queries: workspace.queries, onChanged: { _ in })
        let request = GitResetRequest(path: path, isHard: true)
        let model = GitResetModel(request: request, queries: workspace.queries, service: workspace.service)
        await model.load()
        await model.loadImpact()
        return Fixture(path: path, repository: repository, store: store, model: model)
    }

    @Test func aMatchingSnapshotResets() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace)
        #expect(fixture.model.snapshot?.branch == "main")
        #expect(fixture.model.canReset)
        await fixture.store.confirmReset(fixture.model, in: fixture.repository)
        #expect(try workspace.read("a.txt", in: fixture.path) == "1\n")
        #expect(!FileManager.default.fileExists(atPath: fixture.path + "/b.txt"))
    }

    @Test(arguments: [["commit", "--allow-empty", "-m", "Three"], ["checkout", "-b", "other"], ["add", "a.txt"]])
    func aChangedRepositoryRefuses(change: [String]) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace)
        try await workspace.git(change, in: fixture.path)
        await fixture.store.confirmReset(fixture.model, in: fixture.repository)
        guard case .refused = fixture.store.report?.outcome else { throw GitTestError(message: "reset ran") }
        #expect(try workspace.read("a.txt", in: fixture.path) == "dirty\n")
        #expect(FileManager.default.fileExists(atPath: fixture.path + "/b.txt"))
    }

    @Test func aNewChangedFileRefuses() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace)
        try workspace.write("late\n", to: "b.txt", in: fixture.path)
        await fixture.store.confirmReset(fixture.model, in: fixture.repository)
        #expect(try workspace.read("b.txt", in: fixture.path) == "late\n")
    }

    @Test(arguments: [false, true])
    func aFurtherEditToAChangedFileRefuses(isUntracked: Bool) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let file = isUntracked ? "new.txt" : "a.txt"
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try workspace.write("dirty\n", to: file, in: path)
        let service = workspace.service
        let before = try await service.resetSnapshot(path: path)
        #expect(try await service.resetSnapshot(path: path) == before)
        try workspace.write("dirty and more\n", to: file, in: path)
        let after = try await service.resetSnapshot(path: path)
        #expect(after.dirtyFiles == before.dirtyFiles)
        #expect(before.refusal(comparedWith: after) != nil)
    }

    @Test func aLargeDirtyBinaryDoesNotBlockTheSnapshot() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("One", file: "data.bin", text: "\0", in: path)
        let url = URL(fileURLWithPath: path + "/data.bin")
        var bytes = Data(count: 56 * 1024 * 1024)
        bytes.withUnsafeMutableBytes { buffer in
            if let base = buffer.baseAddress { arc4random_buf(base, buffer.count) }
        }
        bytes[0] = 0
        try bytes.write(to: url)
        let before = try await workspace.service.resetSnapshot(path: path)
        bytes[1] &+= 1
        try bytes.write(to: url)
        let after = try await workspace.service.resetSnapshot(path: path)
        #expect(before.refusal(comparedWith: after) != nil)
    }

    @Test func aStagedContentChangeRefuses() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try workspace.write("staged\n", to: "a.txt", in: path)
        try await workspace.git(["add", "a.txt"], in: path)
        try workspace.write("worktree\n", to: "a.txt", in: path)
        let before = try await workspace.service.resetSnapshot(path: path)
        try workspace.write("other\n", to: "a.txt", in: path)
        try await workspace.git(["add", "a.txt"], in: path)
        try workspace.write("worktree\n", to: "a.txt", in: path)
        let after = try await workspace.service.resetSnapshot(path: path)
        #expect(before.refusal(comparedWith: after) != nil)
    }

    @Test func eachDifferenceHasARefusal() {
        let base = GitResetSnapshot(head: "aaaa", branch: "main", dirtyFiles: [" M a"])
        #expect(base.refusal(comparedWith: base) == nil)
        #expect(base.refusal(comparedWith: GitResetSnapshot(head: "bbbb", branch: "main", dirtyFiles: [" M a"]))?.hasPrefix("HEAD") == true)
        #expect(base.refusal(comparedWith: GitResetSnapshot(head: "aaaa", branch: nil, dirtyFiles: [" M a"])) != nil)
        #expect(base.refusal(comparedWith: GitResetSnapshot(head: "aaaa", branch: "main", dirtyFiles: [])) != nil)
    }

    @Test func anUntrustedConfigBlocksTheSheetWithoutRunningStatus() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try await workspace.git(["config", "filter.x.clean", "cat"], in: path)
        let request = GitResetRequest(path: path, isHard: true)
        let model = GitResetModel(request: request, queries: workspace.queries, service: workspace.service)
        await model.load()
        #expect(model.snapshot == nil && model.problem != nil && !model.canReset && model.commits.isEmpty)
    }

    @Test func aConfigChangeAfterLoadRefusesTheImpact() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace)
        try await workspace.git(["config", "filter.x.clean", "cat"], in: fixture.path)
        await fixture.model.loadImpact()
        #expect(fixture.model.snapshot == nil && fixture.model.problem != nil && !fixture.model.canReset)
    }

    @Test func aMergePreselectsTheFirstParent() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("One", file: "a.txt", text: "1\n", in: path)
        try await workspace.git(["checkout", "-b", "side"], in: path)
        try await workspace.commit("Side", file: "b.txt", text: "b\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main", file: "c.txt", text: "c\n", in: path)
        try await workspace.git(["merge", "--no-ff", "-m", "Merge", "side"], in: path)
        let request = GitResetRequest(path: path, isHard: false)
        let model = GitResetModel(request: request, queries: workspace.queries, service: workspace.service)
        await model.load()
        let parent = try await workspace.git(["rev-parse", "HEAD~1"], in: path).trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(model.target == parent)
        #expect(!model.commits.map(\.subject).contains("Side"))
    }

    @Test func unreadableCommitsDisableReset() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let fixture = try await fixture(workspace)
        let queries = GitRepositoryQueries(runner: FakeCommandRunner { _ in CommandResult(standardOutput: "", exitCode: 128) })
        let model = GitResetModel(request: GitResetRequest(path: fixture.path, isHard: true), queries: queries, service: workspace.service)
        await model.load()
        #expect(model.problem != nil && model.snapshot == nil && !model.canReset)
    }
}
