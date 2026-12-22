import Foundation
import Testing

@testable import BethCore

struct CrashReportSeenStoreTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("crash-seen-\(UUID().uuidString)")
    private var url: URL { directory.appendingPathComponent("crash-reports-seen.json") }

    private func report(_ id: String, offset: TimeInterval) -> CrashReport {
        let summary = CrashSummary(
            identity: .init(incidentId: id, timestamp: Date(timeIntervalSince1970: offset), appVersion: "1.0.0"),
            failure: .init(exceptionType: "EXC_CRASH", signal: "SIGABRT"), trace: .init(frames: []))
        return CrashReport(summary: summary, fileURL: directory.appendingPathComponent("Beth-\(id).ips"))
    }

    @Test func surfacesEachCrashOnce() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = CrashReportSeenStore(url: url)
        let reports = [report("first", offset: 1), report("second", offset: 2)]

        #expect(store.takeUnseen(reports)?.id == "second")
        #expect(CrashReportSeenStore(url: url).takeUnseen(reports) == nil)
        #expect(store.takeUnseen(reports + [report("third", offset: 3)])?.id == "third")
    }

    @Test func writesPrivateFile() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = CrashReportSeenStore(url: url).takeUnseen([report("first", offset: 1)])
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)

        #expect(attributes[.posixPermissions] as? Int == 0o600)
    }

    @Test func unreadableFileCountsAsNothingSeen() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: url)

        #expect(CrashReportSeenStore(url: url).seenIds().isEmpty)
    }
}
