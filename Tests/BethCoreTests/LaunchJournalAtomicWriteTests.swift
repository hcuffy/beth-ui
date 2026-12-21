import Foundation
import Testing

@testable import BethCore

struct LaunchJournalAtomicWriteTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("beth-journal-\(UUID().uuidString)")
    private var url: URL { directory.appendingPathComponent("launch-journal.json") }
    private var journal: LaunchJournal { LaunchJournal(url: url, now: { Date(timeIntervalSince1970: 1_000) }) }

    private func permissions(_ path: String) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
    }

    @Test func writesWithPrivatePermissionsAndNoTemporaryFile() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try journal.beginLaunch(appVersion: "1.0.0")
        try journal.enter(.slack)
        #expect(try permissions(directory.path) == 0o700)
        #expect(try permissions(url.path) == 0o600)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["launch-journal.json"])
        #expect(try journal.load().map(\.phase) == [.starting(.slack)])
    }

    @Test func replacesAStaleTemporaryFile() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("stale".utf8).write(to: URL(fileURLWithPath: url.path + ".tmp"))
        try journal.beginLaunch(appVersion: "1.0.0")
        #expect(try permissions(url.path) == 0o600)
        #expect(!FileManager.default.fileExists(atPath: url.path + ".tmp"))
    }

    @Test func keepsTheLastEightLaunches() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        for number in 1...10 { try journal.beginLaunch(appVersion: "\(number)") }
        #expect(try journal.load().map(\.appVersion) == (3...10).map(String.init))
    }

    @Test func stableIsNotRevertedByALaterBreadcrumb() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try journal.beginLaunch(appVersion: "1.0.0")
        try journal.markStable()
        try journal.enter(.voice)
        #expect(try journal.load().map(\.phase) == [.stable])
        try journal.markCleanExit()
        try journal.markStable()
        #expect(try journal.load().map(\.phase) == [.exitedCleanly])
    }

    @Test func unreadableFileThrowsOnLoadAndIsReplacedOnTheNextLaunch() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: url)
        #expect(throws: LaunchJournalError.unreadableFile) { try journal.load() }
        try journal.beginLaunch(appVersion: "1.0.0")
        #expect(try journal.load().count == 1)
    }
}
