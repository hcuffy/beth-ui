import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct ConflictContentSafetyTests {
    private func conflicted(_ workspace: GitTestWorkspace, write: (String, String) async throws -> Void) async throws -> String {
        let path = try await workspace.makeRepository("work")
        try await write(path, "base")
        try await workspace.git(["add", "-A"], in: path)
        try await workspace.git(["commit", "-m", "Base"], in: path)
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await write(path, "topic")
        try await workspace.git(["commit", "-am", "Topic"], in: path)
        try await workspace.git(["checkout", "main"], in: path)
        try await write(path, "main")
        try await workspace.git(["commit", "-am", "Main"], in: path)
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        return path
    }

    private func load(_ workspace: GitTestWorkspace, path: String) async throws -> ConflictDocument {
        let file = try #require(await workspace.queries.unmergedFiles(path: path).first)
        return await ConflictDocumentLoader(queries: workspace.queries).load(file, repositoryPath: path)
    }

    private func resolver(_ workspace: GitTestWorkspace) -> ConflictResolverService {
        ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups)
    }

    @Test func aLatinOneConflictIsWholeFileOnlyAndKeepsItsBytes() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        func bytes(_ label: String) -> Data { Data("caf".utf8) + Data([0xE9]) + Data(" \(label)\n".utf8) }
        let path = try await conflicted(workspace) { path, label in
            try bytes(label).write(to: URL(fileURLWithPath: path + "/latin.txt"))
        }
        let document = try await load(workspace, path: path)
        #expect(document.kind == .binary && !document.isMergeable)
        let repository = await workspace.repositoryModel(at: path)
        guard
            case .succeeded = await resolver(workspace).resolveWholeFile(
                .useTheirs, file: try await workspace.conflict("latin.txt", in: path), in: repository)
        else {
            throw GitTestError(message: "theirs failed")
        }
        #expect(try Data(contentsOf: URL(fileURLWithPath: path + "/latin.txt")) == bytes("topic"))
    }

    @Test func aByteOrderMarkSurvivesLoading() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflicted(workspace) { path, label in
            try workspace.write("\u{FEFF}\(label)\n", to: "bom.txt", in: path)
        }
        let document = try await load(workspace, path: path)
        #expect(Data(document.ours.utf8) == Data("\u{FEFF}main\n".utf8))
    }

    @Test func aSymlinkConflictNeverWritesThroughTheLink() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await conflicted(workspace) { path, label in
            for name in ["base", "topic", "main"] { try workspace.write("keep \(name)\n", to: name + ".target", in: path) }
            try? FileManager.default.removeItem(atPath: path + "/link")
            try FileManager.default.createSymbolicLink(atPath: path + "/link", withDestinationPath: label + ".target")
        }
        let document = try await load(workspace, path: path)
        #expect(document.kind == .symbolicLink && !document.isMergeable)
        let repository = await workspace.repositoryModel(at: path)
        let refused = await resolver(workspace).applyResult("overwritten\n", file: try await workspace.conflict("link", in: path), in: repository)
        guard case .refused = refused else { throw GitTestError(message: "\(refused)") }
        #expect(try workspace.read("main.target", in: path) == "keep main\n")
        guard
            case .succeeded = await resolver(workspace).resolveWholeFile(
                .useTheirs, file: try await workspace.conflict("link", in: path), in: repository)
        else {
            throw GitTestError(message: "theirs failed")
        }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: path + "/link") == "topic.target")
        for name in ["base", "topic", "main"] { #expect(try workspace.read(name + ".target", in: path) == "keep \(name)\n") }
    }

    @Test(arguments: [(ConflictFileChoice.useOurs, 2), (.useTheirs, 3)])
    func aSubmoduleConflictStagesTheChosenCommit(choice: ConflictFileChoice, stage: Int) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Root", file: "root.txt", text: "r\n", in: path)
        let commits = ["1", "2", "3"].map { String(repeating: $0, count: 40) }
        func setSubmodule(_ commit: String, _ message: String) async throws {
            try await workspace.git(["update-index", "--add", "--cacheinfo", "160000,\(commit),sub"], in: path)
            try await workspace.git(["commit", "-m", message], in: path)
        }
        try await setSubmodule(commits[0], "Base")
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await setSubmodule(commits[2], "Topic")
        try await workspace.git(["checkout", "main"], in: path)
        try await setSubmodule(commits[1], "Main")
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        let document = try await load(workspace, path: path)
        #expect(document.kind == .submodule)
        let repository = await workspace.repositoryModel(at: path)
        let outcome = await resolver(workspace).resolveWholeFile(choice, file: try await workspace.conflict("sub", in: path), in: repository)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try await workspace.git(["ls-files", "-s", "sub"], in: path).hasPrefix("160000 \(commits[stage - 1]) 0"))
    }

    @Test(arguments: [UnmergedKind.bothModified, .deletedByUs])
    func aFailedShowIsALoadErrorNotAnEmptySide(kind: UnmergedKind) async {
        let queries = GitRepositoryQueries(
            runner: FakeCommandRunner { request in
                GitInvocation.subcommand(of: request) == "show"
                    ? CommandResult(standardOutput: "", exitCode: 128) : CommandResult(standardOutput: "4\n")
            })
        let stage = UnmergedStage(mode: "100644", object: String(repeating: "a", count: 40))
        let file = UnmergedFile(path: "file.txt", kind: kind, stages: [1: stage, 3: stage])
        let document = await ConflictDocumentLoader(queries: queries).load(file, repositoryPath: "/work/alpha")
        #expect(document.kind == .unreadable && !document.isMergeable)
    }
}
