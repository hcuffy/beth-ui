import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct ConflictRebaseTests {
    private func conflictedRebase(_ workspace: GitTestWorkspace) async throws -> String {
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "file.txt", text: "a\nb\nc\n", in: path)
        try await workspace.git(["checkout", "-b", "feature"], in: path)
        try await workspace.commit("Feature edit", file: "file.txt", text: "a\nfeature\nc\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main edit", file: "file.txt", text: "a\nmain\nc\n", in: path)
        try await workspace.git(["checkout", "feature"], in: path)
        try await workspace.git(["rebase", "main"], in: path, allowFailure: true)
        return path
    }

    @Test func rebaseConflictProducesRebaseStagesAndLabels() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedRebase(workspace)
        #expect(RepositoryOperationDetector.detect(repositoryPath: path) == .rebase)
        let unmerged = await workspace.queries.unmergedFiles(path: path)
        #expect(unmerged.map(\.path) == ["file.txt"] && unmerged.map(\.kind) == [.bothModified])
        #expect(unmerged.first?.stages.keys.sorted() == [1, 2, 3])
        let document = await ConflictDocumentLoader(queries: workspace.queries).load(unmerged[0], repositoryPath: path)
        #expect(document.kind == .text)
        #expect(document.base == "a\nb\nc\n" && document.ours == "a\nmain\nc\n" && document.theirs == "a\nfeature\nc\n")
        let context = await ConflictContextReader(queries: workspace.queries).read(repositoryPath: path, operation: .rebase, currentBranch: "feature")
        let labels = ConflictLabels.make(context)
        #expect(labels.ours == "Upstream (main)")
        #expect(labels.theirs.hasPrefix("Your commit (") && labels.theirs.hasSuffix("Feature edit)"))
        #expect(context.currentBranch == "feature")
        var session = MergeSession(base: document.base, ours: document.ours, theirs: document.theirs)
        #expect(session.unresolvedConflictCount == 1)
        session.resolve(session.unresolvedConflictIndexes[0], as: .theirsThenOurs)
        #expect(session.resultText == "a\nfeature\nmain\nc\n")
    }

    @Test func applyAddAndContinueFinishesTheRebase() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflictedRebase(workspace)
        let repository = await workspace.repositoryModel(at: path)
        let resolver = ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups)
        let applied = await resolver.applyResult("a\nresolved\nc\n", file: try await workspace.conflict("file.txt", in: path), in: repository)
        guard case .succeeded = applied else { throw GitTestError(message: "\(applied)") }
        #expect(await workspace.queries.unmergedFiles(path: path).isEmpty)
        let finished = await resolver.finish(.rebase, in: repository)
        guard case .succeeded = finished else { throw GitTestError(message: "\(finished)") }
        #expect(RepositoryOperationDetector.detect(repositoryPath: path) == nil)
        #expect(try await workspace.git(["log", "--format=%s", "-n", "2"], in: path) == "Feature edit\nMain edit\n")
        #expect(try workspace.read("file.txt", in: path) == "a\nresolved\nc\n")
    }

    @Test func mergeConflictUsesMergeLabelsAndAbortWorks() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "file.txt", text: "a\nb\n", in: path)
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await workspace.commit("Topic", file: "file.txt", text: "a\ntopic\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main", file: "file.txt", text: "a\nmain\n", in: path)
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        #expect(RepositoryOperationDetector.detect(repositoryPath: path) == .merge)
        let context = await ConflictContextReader(queries: workspace.queries).read(repositoryPath: path, operation: .merge, currentBranch: "main")
        let labels = ConflictLabels.make(context)
        #expect(labels.ours == "Your branch (main)" && labels.theirs == "Incoming (topic)")
        let repository = await workspace.repositoryModel(at: path)
        guard case .succeeded = await workspace.service.perform(.abortOperation(.merge), in: repository, confirmation: .abort) else {
            throw GitTestError(message: "abort failed")
        }
        #expect(RepositoryOperationDetector.detect(repositoryPath: path) == nil)
    }

    @Test func addAddConflictHasAnEmptyBase() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Root", file: "root.txt", text: "r\n", in: path)
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await workspace.commit("Topic", file: "new.txt", text: "topic\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main", file: "new.txt", text: "main\n", in: path)
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        let unmerged = await workspace.queries.unmergedFiles(path: path)
        #expect(unmerged.map(\.kind) == [.bothAdded])
        let document = await ConflictDocumentLoader(queries: workspace.queries).load(unmerged[0], repositoryPath: path)
        #expect(document.base.isEmpty && document.ours == "main\n" && document.theirs == "topic\n")
        #expect(MergeSession(base: document.base, ours: document.ours, theirs: document.theirs).unresolvedConflictCount == 1)
    }

    @Test func deleteModifyOffersKeepOrDelete() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "gone.txt", text: "x\n", in: path)
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await workspace.commit("Edit", file: "gone.txt", text: "edited\n", in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.git(["rm", "gone.txt"], in: path)
        try await workspace.git(["commit", "-m", "Delete"], in: path)
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        let unmerged = await workspace.queries.unmergedFiles(path: path)
        #expect(unmerged.map(\.kind) == [.deletedByUs])
        let document = await ConflictDocumentLoader(queries: workspace.queries).load(unmerged[0], repositoryPath: path)
        #expect(document.kind == .deletedByUs && !document.isMergeable && document.theirs == "edited\n")
        let repository = await workspace.repositoryModel(at: path)
        let resolver = ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups)
        guard case .succeeded = await resolver.resolveWholeFile(.useTheirs, file: unmerged[0], in: repository) else {
            throw GitTestError(message: "keep failed")
        }
        #expect(try workspace.read("gone.txt", in: path) == "edited\n")
        #expect(await workspace.queries.unmergedFiles(path: path).isEmpty)
    }

    @Test func binaryAndOversizedFilesAreOnlyWholeFile() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "data.bin", text: "base\0bin", in: path)
        try await workspace.commit("Big", file: "big.txt", text: "x\n", in: path)
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await workspace.commit("Topic bin", file: "data.bin", text: "topic\0bin", in: path)
        try await workspace.commit("Topic big", file: "big.txt", text: String(repeating: "topic line\n", count: 250_000), in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await workspace.commit("Main bin", file: "data.bin", text: "main\0bin", in: path)
        try await workspace.commit("Main big", file: "big.txt", text: String(repeating: "main line\n", count: 250_000), in: path)
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        let loader = ConflictDocumentLoader(queries: workspace.queries)
        let unmerged = await workspace.queries.unmergedFiles(path: path)
        let kinds = Dictionary(
            uniqueKeysWithValues: await withTaskGroup(of: (String, ConflictDocumentKind).self) { group in
                for file in unmerged { group.addTask { (file.path, await loader.load(file, repositoryPath: path).kind) } }
                var result: [(String, ConflictDocumentKind)] = []
                for await item in group { result.append(item) }
                return result
            })
        #expect(kinds["data.bin"] == .binary && kinds["big.txt"] == .oversized)
        #expect(ConflictDocument.isBinary("a\0b") && !ConflictDocument.isBinary("plain"))
        let repository = await workspace.repositoryModel(at: path)
        let resolver = ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups)
        guard case .succeeded = await resolver.resolveWholeFile(.useOurs, file: try await workspace.conflict("data.bin", in: path), in: repository)
        else {
            throw GitTestError(message: "ours failed")
        }
        #expect(try workspace.read("data.bin", in: path) == "main\0bin")
    }

    @Test func unsafePathsAreRejected() {
        #expect(ConflictResolverService.safeUrl(for: "../outside", repositoryPath: "/tmp/repo") == nil)
        #expect(ConflictResolverService.safeUrl(for: "/etc/passwd", repositoryPath: "/tmp/repo") == nil)
        #expect(ConflictResolverService.safeUrl(for: "dir/file.txt", repositoryPath: "/tmp/repo") != nil)
        for path in ["./.git/hooks/pre-commit", "sub/.GIT/config", ".git/config", "dir//file.txt", "dir/./file.txt"] {
            #expect(ConflictResolverService.safeUrl(for: path, repositoryPath: "/tmp/repo") == nil)
        }
    }
}
