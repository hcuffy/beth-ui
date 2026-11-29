import Foundation
import Testing

@testable import BethCore

struct TaskSeenStorageTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeStorage() -> (TaskSeenStorage, String) {
        let directory = NSTemporaryDirectory() + "beth-seen-" + UUID().uuidString
        return (TaskSeenStorage(paths: BethSupportPaths(directory: directory)), directory)
    }

    @Test func missingFileLoadsEmpty() {
        #expect(makeStorage().0.load(now: now).isEmpty)
    }

    @Test func savedIdsRoundTripAndHoldOnlyIdsAndDates() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try storage.save(["n1": now, "n2": now.addingTimeInterval(-60)], now: now)
        #expect(storage.load(now: now) == ["n1": now, "n2": now.addingTimeInterval(-60)])
        let text = try String(contentsOfFile: BethSupportPaths(directory: directory).taskSeen, encoding: .utf8)
        #expect(!text.contains("title"))
    }

    @Test func entriesOlderThanThirtyDaysArePruned() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let day: TimeInterval = 24 * 60 * 60
        try storage.save(["old": now.addingTimeInterval(-31 * day), "recent": now.addingTimeInterval(-29 * day)], now: now)
        #expect(Set(storage.load(now: now).keys) == ["recent"])
        let later = now.addingTimeInterval(2 * day)
        #expect(storage.load(now: later).isEmpty)
    }

    @Test func corruptFileLoadsEmpty() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try "not json".write(toFile: BethSupportPaths(directory: directory).taskSeen, atomically: true, encoding: .utf8)
        #expect(storage.load(now: now).isEmpty)
    }
}
