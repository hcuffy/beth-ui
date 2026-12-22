import Foundation
import Testing

@testable import BethCore

struct CrashReportReaderTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("crash-reader-\(UUID().uuidString)")

    private func write(_ data: Data, to name: String) throws {
        let file = directory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
    }

    @Test func readsReportsAndRetiredNewestFirstAndSkipsBadFiles() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try write(CrashReportFixtures.data(.init(incidentId: "older", timestamp: "2026-12-19 10:00:00.00 +0000")), to: "Beth-a.ips")
        try write(CrashReportFixtures.data(.init(incidentId: "newer")), to: "Retired/Beth-b.ips")
        try write(CrashReportFixtures.data(.init(incidentId: "newer")), to: "Beth-copy.ips")
        try write(Data("broken".utf8), to: "Beth-broken.ips")
        try write(CrashReportFixtures.data(.init(incidentId: "other-app")), to: "Other-c.ips")

        let reports = CrashReportReader(directory: directory).reports(since: .distantPast)

        #expect(reports.map(\.id) == ["newer", "older"])
    }

    @Test func usesFileDateWhenTimestampIsUnreadable() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try write(CrashReportFixtures.data(.init(timestamp: "yesterday")), to: "Beth-a.ips")
        let modified = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes(
            [.modificationDate: modified], ofItemAtPath: directory.appendingPathComponent("Beth-a.ips").path)

        let reports = CrashReportReader(directory: directory).reports(since: .distantPast)

        #expect(reports.map(\.summary.timestamp) == [modified])
    }

    @Test func ignoresFilesOlderThanCutoff() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try write(CrashReportFixtures.data(), to: "Beth-a.ips")

        #expect(CrashReportReader(directory: directory).reports(since: .distantFuture).isEmpty)
    }

    @Test func missingDirectoryGivesNoReports() {
        #expect(CrashReportReader(directory: directory).reports(since: .distantPast).isEmpty)
    }
}
