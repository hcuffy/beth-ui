import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct ConflictApplyHardeningTests {
    @Test func symlinkedParentOutsideTheRepositoryIsRefused() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let repository = try await workspace.makeRepository("work")
        let outside = workspace.directory("outside")
        try FileManager.default.createDirectory(atPath: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: repository + "/link", withDestinationPath: outside)
        #expect(ConflictResolverService.safeUrl(for: "link/file.txt", repositoryPath: repository) == nil)
    }

    @Test func symlinkedFileOutsideTheRepositoryIsRefusedAndInsideIsResolved() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let repository = try await workspace.makeRepository("work")
        try workspace.write("secret\n", to: "../outside.txt", in: repository)
        try workspace.write("x\n", to: "real.txt", in: repository)
        try FileManager.default.createSymbolicLink(atPath: repository + "/out.txt", withDestinationPath: "../outside.txt")
        try FileManager.default.createSymbolicLink(atPath: repository + "/in.txt", withDestinationPath: "real.txt")
        #expect(ConflictResolverService.safeUrl(for: "out.txt", repositoryPath: repository) == nil)
        #expect(ConflictResolverService.safeUrl(for: "in.txt", repositoryPath: repository)?.lastPathComponent == "in.txt")
        #expect(ConflictResolverService.safeUrl(for: ".git/config", repositoryPath: repository) == nil)
        #expect(ConflictResolverService.safeUrl(for: "new/dir/file.txt", repositoryPath: repository) != nil)
    }

    @Test func aFileNamedLikePathspecMagicResolvesOnlyItself() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        let magic = ":(exclude)plain.txt"
        func commitBoth(_ text: String, _ message: String) async throws {
            try workspace.write(text, to: "plain.txt", in: path)
            try workspace.write(text, to: magic, in: path)
            try await workspace.git(["--literal-pathspecs", "add", "--", "plain.txt", magic], in: path)
            try await workspace.git(["commit", "-m", message], in: path)
        }
        try await commitBoth("base\n", "Base")
        try await workspace.git(["checkout", "-b", "topic"], in: path)
        try await commitBoth("topic\n", "Topic")
        try await workspace.git(["checkout", "main"], in: path)
        try await commitBoth("main\n", "Main")
        try await workspace.git(["merge", "topic"], in: path, allowFailure: true)
        let repository = await workspace.repositoryModel(at: path)
        let resolver = ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups)
        let outcome = await resolver.resolveWholeFile(.useTheirs, file: try await workspace.conflict(magic, in: path), in: repository)
        guard case .succeeded = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try workspace.read(magic, in: path) == "topic\n")
        #expect(await workspace.queries.unmergedFiles(path: path).map(\.path) == ["plain.txt"])
    }

    @Test func applyBacksUpTheMarkerFileWithPrivatePermissions() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.makeConflict("dir/file.txt", in: path)
        let withMarkers = "<<<<<<< HEAD\nx\n=======\ny\n>>>>>>> topic\n"
        try workspace.write(withMarkers, to: "dir/file.txt", in: path)
        let repository = await workspace.repositoryModel(at: path)
        let resolver = ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: workspace.backups)
        let outcome = await resolver.applyResult("resolved\n", file: try await workspace.conflict("dir/file.txt", in: path), in: repository)
        guard case .succeeded(let message) = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try workspace.read("dir/file.txt", in: path) == "resolved\n")
        let names = workspace.backups.backupNames(forRepositoryPath: path)
        #expect(names.count == 1)
        let directory = workspace.backups.repositoryDirectory(forRepositoryPath: path)
        let backupFile = directory.appendingPathComponent(names[0] + "/dir/file.txt")
        #expect(message.contains(backupFile.path))
        #expect(try String(contentsOf: backupFile, encoding: .utf8) == withMarkers)
        func permissions(_ url: URL) throws -> Int {
            (try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) ?? 0
        }
        #expect(try permissions(backupFile) == 0o600)
        #expect(try permissions(backupFile.deletingLastPathComponent()) == 0o700)
        #expect(try permissions(directory.appendingPathComponent(names[0])) == 0o700)
        #expect(try permissions(directory) == 0o700)
    }

    @Test func onlyTheLastTwentyBackupsAreKept() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try workspace.write("x\n", to: "f.txt", in: path)
        let store = workspace.backups
        for _ in 0..<25 {
            _ = try store.backup(fileAt: URL(fileURLWithPath: path + "/f.txt"), relativePath: "f.txt", repositoryPath: path)
        }
        #expect(store.backupNames(forRepositoryPath: path).count == ConflictBackupStore.keepCount)
    }

    @Test func aFailedBackupStopsTheApply() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.makeConflict("f.txt", in: path)
        try workspace.write("a\n", to: "f.txt", in: path)
        let blocker = workspace.directory("blocker")
        try Data("file".utf8).write(to: URL(fileURLWithPath: blocker))
        let store = ConflictBackupStore(rootDirectory: URL(fileURLWithPath: blocker).appendingPathComponent("backups"))
        let resolver = ConflictResolverService(actions: workspace.service, queries: workspace.queries, backups: store)
        let outcome = await resolver.applyResult(
            "new\n", file: try await workspace.conflict("f.txt", in: path), in: await workspace.repositoryModel(at: path))
        guard case .failed = outcome else { throw GitTestError(message: "\(outcome)") }
        #expect(try workspace.read("f.txt", in: path) == "a\n")
    }

    @Test func displayPathUsesTheHomeShortcut() {
        let store = ConflictBackupStore()
        #expect(store.displayPath(forRepositoryPath: "/tmp/r").hasPrefix("~/Library/Application Support/Beth/backups/"))
    }
}
