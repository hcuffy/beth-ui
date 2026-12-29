import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct GitAbortConfirmationTests {
    private struct Conflict {
        let store: GitActionsStore
        let repository: GitRepository
    }

    private func conflictedMerge(_ workspace: GitTestWorkspace) async throws -> Conflict {
        let path = try await workspace.makeRepository("work")
        try await workspace.makeConflict("file.txt", in: path)
        try workspace.write("my manual edit\n", to: "file.txt", in: path)
        let store = GitActionsStore(service: workspace.service, queries: workspace.queries, onChanged: { _ in })
        return Conflict(store: store, repository: await workspace.repositoryModel(at: path))
    }

    private func isMerging(_ conflict: Conflict) -> Bool {
        RepositoryOperationDetector.detect(repositoryPath: conflict.repository.path) == .merge
    }

    @Test func askingToAbortKeepsTheMergeAndTheEdits() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let conflict = try await conflictedMerge(workspace)
        conflict.store.presentAbort(.merge, for: conflict.repository)
        let request = GitAbortRequest(path: conflict.repository.path, operation: .merge)
        #expect(conflict.store.sheet == .abort(request))
        #expect(request.warning.contains("resolved files"))
        #expect(!conflict.store.isBusy)
        #expect(isMerging(conflict))
        #expect(try workspace.read("file.txt", in: conflict.repository.path) == "my manual edit\n")
    }

    @Test func anUnconfirmedAbortDoesNothing() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let conflict = try await conflictedMerge(workspace)
        await conflict.store.run(.abortOperation(.merge), in: conflict.repository)
        #expect(conflict.store.report?.outcome == .refused("Confirm the abort first. Nothing was changed."))
        #expect(isMerging(conflict))
        #expect(try workspace.read("file.txt", in: conflict.repository.path) == "my manual edit\n")
    }

    @Test func theServiceRefusesAnUnconfirmedAbort() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let conflict = try await conflictedMerge(workspace)
        let outcome = await workspace.service.perform(.abortOperation(.merge), in: conflict.repository)
        #expect(outcome == .refused("Confirm the abort first. Nothing was changed."))
        #expect(isMerging(conflict))
    }

    @Test func askingForConflictsSignalsAnOpenWindow() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let conflict = try await conflictedMerge(workspace)
        let path = conflict.repository.path
        #expect(conflict.store.conflictRequests[path] == nil)
        conflict.store.requestConflicts(for: conflict.repository)
        conflict.store.requestConflicts(for: conflict.repository)
        #expect(conflict.store.conflictRequests[path] == 2)
    }

    @Test func aConfirmedAbortEndsTheMerge() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let conflict = try await conflictedMerge(workspace)
        await conflict.store.confirmAbort(GitAbortRequest(path: conflict.repository.path, operation: .merge), in: conflict.repository)
        #expect(!isMerging(conflict))
        #expect(try workspace.read("file.txt", in: conflict.repository.path) == "main\n")
    }
}
