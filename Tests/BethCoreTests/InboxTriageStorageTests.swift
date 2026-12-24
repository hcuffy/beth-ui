import Foundation
import Testing

@testable import BethCore

struct InboxTriageStorageTests {
    private let now = InboxFixtures.base
    private let day: TimeInterval = 24 * 60 * 60

    private func makeStorage() -> (InboxTriageStorage, String) {
        let directory = NSTemporaryDirectory() + "beth-triage-" + UUID().uuidString
        return (InboxTriageStorage(paths: BethSupportPaths(directory: directory)), directory)
    }

    @Test func missingFileLoadsEmpty() throws {
        #expect(try makeStorage().0.load(now: now) == .empty)
    }

    @Test func recordsRoundTripWithoutTextAndWithRestrictedPermissions() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let records = [
            "task:a": InboxTriageRecord(state: .done(revision: "r1"), recordedAt: now),
            "slack:b": InboxTriageRecord(state: .snoozed(until: now.addingTimeInterval(3600)), recordedAt: now),
        ]
        let memory = InboxMemory(records: records, knownIssues: ["task:github:issue:example/app:#1": now], baselinedSources: ["github"])
        try storage.save(memory, now: now)
        #expect(try storage.load(now: now) == memory)
        let path = BethSupportPaths(directory: directory).inboxTriage
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        #expect((attributes[.posixPermissions] as? Int) == 0o600)
        let folder = try FileManager.default.attributesOfItem(atPath: directory)
        #expect((folder[.posixPermissions] as? Int) == 0o700)
        #expect(!(try String(contentsOfFile: path, encoding: .utf8)).contains("title"))
    }

    @Test func recordsOlderThanThirtyDaysArePruned() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let records = [
            "old": InboxTriageRecord(state: .done(revision: "r"), recordedAt: now.addingTimeInterval(-31 * day)),
            "recent": InboxTriageRecord(state: .done(revision: "r"), recordedAt: now.addingTimeInterval(-29 * day)),
        ]
        let known = ["oldIssue": now.addingTimeInterval(-31 * day), "recentIssue": now.addingTimeInterval(-1 * day)]
        try storage.save(InboxMemory(records: records, knownIssues: known, baselinedSources: []), now: now)
        let loaded = try storage.load(now: now)
        #expect(Set(loaded.records.keys) == ["recent"])
        #expect(Set(loaded.knownIssues.keys) == ["recentIssue"])
    }

    @Test func corruptFileIsReported() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try "not json".write(toFile: BethSupportPaths(directory: directory).inboxTriage, atomically: true, encoding: .utf8)
        #expect(throws: StoredFileProblem.damaged) { try storage.load(now: now) }
    }
}
