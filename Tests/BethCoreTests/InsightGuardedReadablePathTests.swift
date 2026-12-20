import Foundation
import Testing

@testable import BethCore

struct InsightGuardedReadablePathTests {
    private func makeFolder() throws -> String {
        let path = NSTemporaryDirectory() + "beth-readable-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    @Test func allowedExistingFileIsReturned() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let file = folder + "/statev2.sqlite"
        try Data("x".utf8).write(to: URL(fileURLWithPath: file))
        let guarded = InsightGuardedFileSystem(base: RealInsightFileSystem())
        #expect(guarded.readablePath(file) == RealInsightFileSystem().resolvedPath(of: file))
        #expect(guarded.readableSize(at: file) == 1)
        #expect(guarded.skippedProtectedCount == 0)
    }

    @Test func linkIsReturnedAsItsCanonicalPath() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let real = folder + "/real.sqlite"
        try Data("x".utf8).write(to: URL(fileURLWithPath: real))
        let link = folder + "/statev2.sqlite"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: real)
        let guarded = InsightGuardedFileSystem(base: RealInsightFileSystem())
        let canonical = RealInsightFileSystem().resolvedPath(of: real)
        #expect(guarded.readablePath(link) == canonical)
        #expect(guarded.readablePath(link) != link)
        #expect(guarded.skippedProtectedCount == 0)
    }

    @Test func missingFileIsNotReadable() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let guarded = InsightGuardedFileSystem(base: RealInsightFileSystem())
        #expect(guarded.readablePath(folder + "/missing.sqlite") == nil)
        #expect(guarded.readableSize(at: folder + "/missing.sqlite") == nil)
    }

    @Test func protectedPathIsRefusedCountedAndNeverTouched() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let protectedFolder = folder + "/secrets"
        try FileManager.default.createDirectory(atPath: protectedFolder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: URL(fileURLWithPath: protectedFolder + "/statev2.sqlite"))
        let recorder = RecordingInsightFileSystem()
        let guarded = InsightGuardedFileSystem(base: recorder)
        #expect(guarded.readablePath(protectedFolder + "/statev2.sqlite") == nil)
        #expect(guarded.readableSize(at: protectedFolder + "/statev2.sqlite") == nil)
        #expect(guarded.skippedProtectedCount == 2)
        #expect(recorder.calls.isEmpty)
    }

    @Test func linkIntoAProtectedFolderIsRefused() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(atPath: folder) }
        let protectedFolder = folder + "/token-store"
        try FileManager.default.createDirectory(atPath: protectedFolder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: URL(fileURLWithPath: protectedFolder + "/real.sqlite"))
        let link = folder + "/statev2.sqlite"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: protectedFolder + "/real.sqlite")
        let guarded = InsightGuardedFileSystem(base: RealInsightFileSystem())
        #expect(guarded.readablePath(link) == nil)
        #expect(guarded.skippedProtectedCount == 1)
    }

    @Test func protectedT3HomeIsNeverOpenedByTheSource() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        let protectedBase = home.path + "/secret-home"
        try home.addT3Messages([("thread", "Hidden T3 prompt text here", home.hoursAgo(1), "user")], under: protectedBase)
        let recorder = RecordingInsightFileSystem()
        let source = InsightSessionsSource(
            locations: InsightSessionLocations(claudeFolders: { [] }, homeDirectory: protectedBase))
        let context = InsightScanContext(request: makeInsightRequest(), fileSystem: InsightGuardedFileSystem(base: recorder), now: home.now)
        let output = await source.collect(context: context)
        #expect(output.sessions?.isEmpty == true)
        #expect(output.unreadableSources.isEmpty)
        #expect(!recorder.calls.contains { $0.contains("statev2") })
        #expect(recorder.calls.isEmpty)
    }
}
