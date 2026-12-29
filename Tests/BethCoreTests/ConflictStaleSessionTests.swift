import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct ConflictStaleSessionTests {
    private func model(_ workspace: GitTestWorkspace, path: String) async throws -> ConflictResolverModel {
        let defaults = try #require(UserDefaults(suiteName: "beth-stale-session-\(UUID().uuidString)"))
        let repository = await workspace.repositoryModel(at: path)
        let environment = ConflictResolverEnvironment(
            service: ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups),
            settings: AppSettings(userDefaults: defaults),
            aiService: AIResolveService(executable: nil, runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }),
            repositoryProvider: { repository }, onChanged: { _ in })
        return ConflictResolverModel(repositoryPath: path, environment: environment)
    }

    private func twoStopRebase(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "file.txt", text: "a\nb\nc\n", in: path)
        try await workspace.git(["checkout", "-b", "feature"], in: path)
        try await workspace.commit("First", file: "file.txt", text: "a\nfirst\nc\n", in: path)
        try await workspace.commit("Second", file: "file.txt", text: "a\nsecond\nc\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main", file: "file.txt", text: "a\nmain\nc\n", in: path)
        try await workspace.git(["checkout", "feature"], in: path)
        try await workspace.git(["rebase", "main"], in: path, allowFailure: true)
        return path
    }

    @Test func theSecondRebaseStopLoadsFreshStages() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await twoStopRebase(workspace)
        let model = try await model(workspace, path: path)
        await model.load()
        model.mutateSession { $0.resolve($0.unresolvedConflictIndexes[0], as: .oursThenTheirs) }
        #expect(model.session?.resultText == "a\nmain\nfirst\nc\n")
        model.skipApplyConfirmation(for: "file.txt")
        await model.applyCurrentFile()
        #expect(model.allResolved)
        await model.finishOperation()
        #expect(model.operation == .rebase)
        #expect(model.document?.ours == "a\nmain\nfirst\nc\n")
        #expect(model.document?.theirs == "a\nsecond\nc\n")
        #expect(model.session?.resultText != "a\nmain\nfirst\nc\n")
        #expect(model.unresolvedCount == 1)
        #expect(model.needsApplyConfirmation)
        model.mutateSession { $0.resolve($0.unresolvedConflictIndexes[0], as: .acceptTheirs) }
        #expect(model.session?.resultText == "a\nsecond\nc\n")
    }

    @Test func anExternalAbortAndRemergeNeverReusesTheOldMerge() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "file.txt", text: "a\nb\n", in: path)
        for (branch, text) in [("one", "a\none\n"), ("two", "a\ntwo\n")] {
            try await workspace.git(["checkout", "-b", branch, "main"], in: path)
            try await workspace.commit(branch, file: "file.txt", text: text, in: path)
        }
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main", file: "file.txt", text: "a\nmain\n", in: path)
        try await workspace.git(["merge", "one"], in: path, allowFailure: true)
        let model = try await model(workspace, path: path)
        await model.load()
        model.mutateSession { $0.resolve($0.unresolvedConflictIndexes[0], as: .acceptTheirs) }
        model.skipApplyConfirmation(for: "file.txt")
        try await workspace.git(["merge", "--abort"], in: path)
        try await workspace.git(["merge", "two"], in: path, allowFailure: true)
        await model.load()
        #expect(model.unresolvedCount == 1)
        #expect(model.needsApplyConfirmation)
        model.mutateSession { $0.resolve($0.unresolvedConflictIndexes[0], as: .acceptTheirs) }
        #expect(model.session?.resultText == "a\ntwo\n")
    }

    @Test func aResolvedFileIgnoresFurtherChanges() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedMerge(workspace)
        let model = try await model(workspace, path: path)
        await model.load()
        model.environment.settings.aiResolveEnabled = true
        model.mutateSession { $0.resolve($0.unresolvedConflictIndexes[0], as: .acceptTheirs) }
        await model.applyCurrentFile()
        #expect(model.isSelectedResolved)
        let applied = model.session?.resultText
        model.mutateSession { $0.acceptWholeFile(.ours) }
        #expect(model.session?.resultText == applied)
        model.mutateSession { $0.undo() }
        #expect(model.session?.resultText == applied)
    }

    @Test func aFileAppliedWithOpenConflictsOffersNoAiResolve() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedMerge(workspace)
        let model = try await model(workspace, path: path)
        await model.load()
        model.environment.settings.aiResolveEnabled = true
        #expect(model.isAiAvailable)
        await model.applyCurrentFile()
        #expect(model.unresolvedCount == 1)
        #expect(!model.isAiAvailable)
    }

    private func conflictedMerge(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.makeRepository("work")
        try await workspace.makeConflict("file.txt", in: path)
        try await workspace.git(["merge", "--abort"], in: path)
        try await workspace.git(["checkout", "-b", "two", "HEAD~1"], in: path)
        try await workspace.commit("Two", file: "file.txt", text: "two\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        return path
    }

    private func isRefusedAsChanged(_ model: ConflictResolverModel) -> Bool {
        model.statusMessage == .refused(ConflictResolverService.changedConflictRefusal)
    }

    @Test func applyAfterAnExternalRemergeIsRefusedAndReloads() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedMerge(workspace)
        let model = try await model(workspace, path: path)
        await model.load()
        model.mutateSession { $0.resolve($0.unresolvedConflictIndexes[0], as: .acceptTheirs) }
        try await workspace.git(["merge", "--abort"], in: path)
        try await workspace.git(["merge", "two"], in: path, allowFailure: true)
        let untouched = try workspace.read("file.txt", in: path)
        await model.applyCurrentFile()
        #expect(isRefusedAsChanged(model))
        #expect(try workspace.read("file.txt", in: path) == untouched)
        #expect(model.document?.theirs == "two\n")
        #expect(model.unresolvedCount == 1)
    }

    @Test func applyAfterAnExternalAbortLeavesTheCleanFile() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedMerge(workspace)
        let model = try await model(workspace, path: path)
        await model.load()
        model.mutateSession { $0.resolve($0.unresolvedConflictIndexes[0], as: .acceptTheirs) }
        try await workspace.git(["merge", "--abort"], in: path)
        await model.applyCurrentFile()
        #expect(isRefusedAsChanged(model))
        #expect(try workspace.read("file.txt", in: path) == "main\n")
        #expect(try await workspace.git(["status", "--porcelain"], in: path).isEmpty)
        #expect(model.entries.isEmpty)
    }

    @Test func deleteAfterAnExternalAbortKeepsTheFile() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "gone.txt", text: "x\n", in: path)
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await workspace.git(["rm", "gone.txt"], in: path)
        try await workspace.git(["commit", "-m", "Delete"], in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Edit", file: "gone.txt", text: "edited\n", in: path)
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        let model = try await model(workspace, path: path)
        await model.load()
        #expect(model.document?.kind == .deletedByThem)
        try await workspace.git(["merge", "--abort"], in: path)
        await model.resolveWholeFile(.delete)
        #expect(isRefusedAsChanged(model))
        #expect(try workspace.read("gone.txt", in: path) == "edited\n")
        #expect(model.entries.isEmpty)
    }
}
