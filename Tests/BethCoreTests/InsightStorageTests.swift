import Foundation
import Testing

@testable import BethCore

struct InsightStorageTests {
    private func makePaths() -> BethSupportPaths {
        BethSupportPaths(directory: NSTemporaryDirectory() + "beth-insights-\(UUID().uuidString)")
    }

    private func makeInsight() -> Insight {
        var insight = Insight(
            kind: .fixRecurringFailure, signalKey: "make|lint", title: "Lint fails",
            evidence: InsightEvidence(
                count: 4, window: DateInterval(start: Date(timeIntervalSince1970: 1_000_000), duration: 604_800), examples: ["a"]),
            createdAt: Date(timeIntervalSince1970: 1_000_000))
        insight.estimatedMinutesPerWeek = 20
        insight.status = .accepted(InsightAcceptance(acceptedAt: Date(timeIntervalSince1970: 1_100_000), countBefore: 4))
        return insight
    }

    @Test func roundTripKeepsEverything() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let storage = InsightStorage(paths: paths)
        let document = InsightDocument(version: 1, insights: [makeInsight()], skippedProtectedCount: 3)
        try storage.save(document)
        #expect(try storage.load() == document)
    }

    @Test func missingFileLoadsNothing() throws {
        let storage = InsightStorage(paths: makePaths())
        #expect(try storage.load() == nil)
    }

    @Test func permissionsAreOwnerOnly() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try InsightStorage(paths: paths).save(InsightDocument(version: 1, insights: [], skippedProtectedCount: 0))
        let folder = try FileManager.default.attributesOfItem(atPath: paths.directory)[.posixPermissions] as? Int
        let file = try FileManager.default.attributesOfItem(atPath: paths.insights)[.posixPermissions] as? Int
        #expect(folder == 0o700)
        #expect(file == 0o600)
    }

    @Test func newerVersionIsReportedAndLeftAlone() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        let text = #"{"version":99,"insights":[],"skippedProtectedCount":0}"#
        try text.write(toFile: paths.insights, atomically: true, encoding: .utf8)
        #expect(throws: InsightStorageError.unsupportedVersion(99)) { try InsightStorage(paths: paths).load() }
        #expect(try String(contentsOfFile: paths.insights, encoding: .utf8) == text)
    }

    @Test func undecodableFileIsReported() throws {
        let paths = makePaths()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        try "not json".write(toFile: paths.insights, atomically: true, encoding: .utf8)
        #expect(throws: InsightStorageError.unreadableFile) { try InsightStorage(paths: paths).load() }
    }

    @Test func identityIsStableAndKindSpecific() {
        let first = InsightIdentity.id(kind: .createSkill, signalKey: "x")
        #expect(first == InsightIdentity.id(kind: .createSkill, signalKey: "x"))
        #expect(first != InsightIdentity.id(kind: .adjustSkill, signalKey: "x"))
        #expect(first != InsightIdentity.id(kind: .createSkill, signalKey: "y"))
    }
}
