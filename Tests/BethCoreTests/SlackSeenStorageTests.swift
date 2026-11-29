import Foundation
import Testing

@testable import BethCore

struct SlackSeenStorageTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    private func makeStorage() -> (SlackSeenStorage, String) {
        let directory = NSTemporaryDirectory() + "beth-slack-seen-" + UUID().uuidString
        return (SlackSeenStorage(paths: BethSupportPaths(directory: directory)), directory)
    }

    @Test func missingAndCorruptFilesLoadEmpty() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        #expect(storage.load(now: now).isEmpty)
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try "not json".write(toFile: BethSupportPaths(directory: directory).slackSeen, atomically: true, encoding: .utf8)
        #expect(storage.load(now: now).isEmpty)
    }

    @Test func entriesRoundTripAndHoldOnlyChannelIdsAndTimestamps() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let entry = SlackSeenEntry(timestamp: "1700000500.000200", recordedAt: now)
        try storage.save(["C000": entry], now: now)
        #expect(storage.load(now: now) == ["C000": entry])
        let text = try String(contentsOfFile: BethSupportPaths(directory: directory).slackSeen, encoding: .utf8)
        #expect(!text.contains("text"))
        #expect(text.contains("C000"))
    }

    @Test func entriesOlderThanFourteenDaysArePruned() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let old = SlackSeenEntry(timestamp: "1.0", recordedAt: now.addingTimeInterval(-15 * day))
        let recent = SlackSeenEntry(timestamp: "2.0", recordedAt: now.addingTimeInterval(-13 * day))
        try storage.save(["old": old, "recent": recent], now: now)
        #expect(Set(storage.load(now: now).keys) == ["recent"])
        #expect(storage.load(now: now.addingTimeInterval(2 * day)).isEmpty)
        #expect(Set(SlackSeenStorage.pruned(["old": old, "recent": recent], now: now).keys) == ["recent"])
    }
}
