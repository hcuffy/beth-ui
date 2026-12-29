import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct ConflictResolverStateTests {
    private func model(_ workspace: GitTestWorkspace, path: String) async throws -> ConflictResolverModel {
        let defaults = try #require(UserDefaults(suiteName: "beth-resolver-state-\(UUID().uuidString)"))
        let repository = await workspace.repositoryModel(at: path)
        let environment = ConflictResolverEnvironment(
            service: ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups),
            settings: AppSettings(userDefaults: defaults),
            aiService: AIResolveService(executable: nil, runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }),
            repositoryProvider: { repository }, onChanged: { _ in })
        return ConflictResolverModel(repositoryPath: path, environment: environment)
    }

    private func conflicted(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.makeRepository("work")
        try await workspace.makeConflict("file.txt", in: path)
        return path
    }

    @Test func applyIsOffWhileConflictsAreLoading() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflicted(workspace)
        let model = try await model(workspace, path: path)
        await model.load()
        #expect(model.canApply)
        let before = try workspace.read("file.txt", in: path)
        let loading = Task { await model.load() }
        while !model.isLoading { await Task.yield() }
        #expect(!model.canApply)
        await model.applyCurrentFile()
        #expect(try workspace.read("file.txt", in: path) == before)
        await loading.value
        #expect(model.canApply)
    }

    @Test func resolvedFilesLeaveTheListWhenTheMergeIsAborted() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflicted(workspace)
        let model = try await model(workspace, path: path)
        await model.load()
        await model.applyCurrentFile()
        #expect(model.allResolved)
        try await workspace.git(["merge", "--abort"], in: path)
        await model.load()
        #expect(model.entries.isEmpty)
        #expect(model.selectedPath == nil)
    }
}
