import Foundation
import Testing

@testable import BethCore

private struct ApplyHold: Sendable {
    let arrivals = AsyncStream<Void>.makeStream()
    let releases = AsyncStream<Void>.makeStream()

    func waitForArrival() async {
        for await _ in arrivals.stream { break }
    }

    func release() {
        releases.continuation.yield()
    }
}

private struct HeldAddRunner: CommandRunner {
    let hold: ApplyHold
    let base: IsolatedGitRunner

    func run(_ request: CommandRequest) async throws -> CommandResult {
        if request.arguments.contains("add") {
            hold.arrivals.continuation.yield()
            for await _ in hold.releases.stream { break }
        }
        return try await base.run(request)
    }
}

@Suite(.usesPipes)
@MainActor
struct ConflictResolvedFileTests {
    private func loadedModel(_ workspace: GitTestWorkspace, service: GitActionService? = nil) async throws -> ConflictResolverModel {
        let path = try await workspace.makeRepository("work")
        try await workspace.makeConflict("file.txt", in: path)
        let defaults = try #require(UserDefaults(suiteName: "beth-resolved-file-\(UUID().uuidString)"))
        let repository = await workspace.repositoryModel(at: path)
        let environment = ConflictResolverEnvironment(
            service: ConflictResolverService(actions: service ?? workspace.service, queries: workspace.queries, backups: workspace.backups),
            settings: AppSettings(userDefaults: defaults),
            aiService: AIResolveService(executable: nil, runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }),
            repositoryProvider: { repository }, onChanged: { _ in })
        let model = ConflictResolverModel(repositoryPath: path, environment: environment)
        await model.load()
        model.environment.settings.aiResolveEnabled = true
        return model
    }

    private func proposal(for model: ConflictResolverModel) throws -> [AIProposal] {
        let index = try #require(model.session?.unresolvedConflictIndexes.first)
        return [AIProposal(chunkIndex: index, text: "proposed\n", explanation: "why")]
    }

    @Test func aResolvedFileIgnoresFurtherChanges() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let model = try await loadedModel(workspace)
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
        let model = try await loadedModel(workspace)
        #expect(model.isAiAvailable)
        await model.applyCurrentFile()
        #expect(model.unresolvedCount == 1)
        #expect(!model.isAiAvailable)
    }

    @Test func anAiAnswerAfterApplyIsDropped() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let model = try await loadedModel(workspace)
        let proposals = try proposal(for: model)
        let file = try #require(model.selectedEntry?.file)
        await model.applyCurrentFile()
        model.finishAiResolve(.success(proposals), file: file)
        #expect(model.session?.proposals.isEmpty == true)
    }

    @Test func applyingClearsProposalsOnScreen() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let model = try await loadedModel(workspace)
        let file = try #require(model.selectedEntry?.file)
        model.finishAiResolve(.success(try proposal(for: model)), file: file)
        #expect(model.session?.proposals.isEmpty == false)
        await model.applyCurrentFile()
        #expect(model.isSelectedResolved)
        #expect(model.session?.proposals.isEmpty == true)
    }

    @Test func changesDuringApplyAreIgnoredAndReloadWaits() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let hold = ApplyHold()
        let service = GitActionService(
            runnerFactory: { HeldAddRunner(hold: hold, base: IsolatedGitRunner(timeout: $0)) }, inheritedEnvironment: [:])
        let model = try await loadedModel(workspace, service: service)
        let written = model.session?.resultText
        let apply = Task { await model.applyCurrentFile() }
        await hold.waitForArrival()
        model.mutateSession { $0.acceptWholeFile(.theirs) }
        #expect(model.session?.resultText == written)
        try await workspace.git(["reset", "--hard"], in: model.repositoryPath)
        await model.reload()
        #expect(model.entries.count == 1)
        hold.release()
        await apply.value
    }

    @Test func reloadingAfterARemergeOpensTheFileFresh() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let model = try await loadedModel(workspace)
        model.mutateSession { $0.resolve($0.unresolvedConflictIndexes[0], as: .acceptTheirs) }
        model.skipApplyConfirmation(for: "file.txt")
        await model.applyCurrentFile()
        try await workspace.git(["merge", "--abort"], in: model.repositoryPath)
        try await workspace.git(["merge", "topic"], in: model.repositoryPath, allowFailure: true)
        await model.reload()
        #expect(!model.isSelectedResolved)
        #expect(model.unresolvedCount == 1)
        #expect(model.needsApplyConfirmation)
    }
}
