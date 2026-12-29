import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class ListingGate: Sendable {
    let isClosed = Mutex(false)
    let isHolding = Mutex(false)

    var queries: GitRepositoryQueries {
        GitRepositoryQueries(runner: GatedRunner(gate: self), limiter: AsyncSemaphore(limit: 2))
    }
}

private struct GatedRunner: CommandRunner {
    let gate: ListingGate

    func run(_ request: CommandRequest) async throws -> CommandResult {
        let result = try await IsolatedGitRunner(timeout: 30).run(request)
        guard request.arguments.contains("ls-files") else { return result }
        while gate.isClosed.withLock({ $0 }) {
            gate.isHolding.withLock { $0 = true }
            try await Task.sleep(for: .milliseconds(10))
        }
        return result
    }
}

@Suite(.usesPipes)
@MainActor
struct ConflictResolverStateTests {
    private func model(_ workspace: GitTestWorkspace, path: String, queries: GitRepositoryQueries? = nil) async throws -> ConflictResolverModel {
        let defaults = try #require(UserDefaults(suiteName: "beth-resolver-state-\(UUID().uuidString)"))
        let repository = await workspace.repositoryModel(at: path)
        let environment = ConflictResolverEnvironment(
            service: ConflictResolverService(actions: workspace.service, queries: queries ?? workspace.queries, backups: workspace.backups),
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

    @Test func wholeFileChoiceIsOffWhileConflictsAreLoading() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflicted(workspace)
        let model = try await model(workspace, path: path)
        await model.load()
        let before = try workspace.read("file.txt", in: path)
        let loading = Task { await model.load() }
        while !model.isLoading { await Task.yield() }
        await model.resolveWholeFile(.useTheirs)
        #expect(try workspace.read("file.txt", in: path) == before)
        await loading.value
    }

    @Test func aReloadRequestedDuringALoadRunsAfterIt() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflicted(workspace)
        let gate = ListingGate()
        let model = try await model(workspace, path: path, queries: gate.queries)
        await model.load()
        gate.isClosed.withLock { $0 = true }
        let loading = Task { await model.load() }
        #expect(await waitUntil { gate.isHolding.withLock { $0 } })
        try await workspace.git(["merge", "--abort"], in: path)
        await model.reload()
        gate.isClosed.withLock { $0 = false }
        await loading.value
        #expect(model.entries.isEmpty)
        #expect(model.operation == nil)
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
