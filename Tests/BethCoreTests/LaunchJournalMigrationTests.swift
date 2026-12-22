import Foundation
import Testing

@testable import BethCore

struct LaunchJournalMigrationTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("beth-migration-\(UUID().uuidString)")
    private var journal: LaunchJournal { LaunchJournal(url: directory.appendingPathComponent("launch-journal.json")) }
    private var markerPath: String { directory.appendingPathComponent("running").path }

    private func writeMarker() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #expect(FileManager.default.createFile(atPath: markerPath, contents: nil))
    }

    private func begin(isOnlyCopy: Bool = true) -> (session: LaunchSession, decision: LaunchDecision) {
        LaunchSession.begin(
            journal: journal, environment: LaunchEnvironment(appVersion: "2.0.0", isOnlyCopy: isOnlyCopy, legacyMarkerPath: markerPath))
    }

    @Test func aLeftoverRunMarkerBecomesOneUncleanRecordAndIsDeleted() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try writeMarker()

        let decision = begin().decision

        #expect(decision.uncleanStreak == 1)
        #expect(decision.mode == .normal)
        #expect(!FileManager.default.fileExists(atPath: markerPath))
        #expect(try journal.load().map(\.phase) == [.starting(nil), .starting(nil)])
    }

    @Test func noMarkerAddsNoUncleanRecord() throws {
        defer { try? FileManager.default.removeItem(at: directory) }

        #expect(begin().decision.uncleanStreak == 0)
        #expect(try journal.load().count == 1)
    }

    @Test func aSecondCopyDoesNotTouchTheRunningCopysRecord() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = begin()
        try writeMarker()

        let second = begin(isOnlyCopy: false)
        second.session.enter(.slack)
        second.session.markCleanExit()

        #expect(second.decision.uncleanStreak == 0)
        #expect(FileManager.default.fileExists(atPath: markerPath))
        #expect(try journal.load().map(\.phase) == [.starting(nil)])
    }

    @Test func aRelaunchWhileTheOldCopyExitsIsStillTracked() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        begin().session.markCleanExit()

        begin(isOnlyCopy: false).session.enter(.tasks)

        #expect(try journal.load().map(\.phase) == [.exitedCleanly, .starting(.tasks)])
    }

    @Test func aFailedRelaunchReopensTheRecordAsStable() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = begin().session
        session.markCleanExit()

        session.reopen()

        #expect(try journal.load().map(\.phase) == [.exitedCleanly, .stable])
    }
}
