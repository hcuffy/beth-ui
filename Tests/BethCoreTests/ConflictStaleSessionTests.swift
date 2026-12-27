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
}
