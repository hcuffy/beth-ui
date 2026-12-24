import Foundation
import Testing

@testable import BethCore

@MainActor
struct InboxSeenTests {
    private let now = InboxFixtures.base

    private func makeStorage() -> (InboxTriageStorage, String) {
        let directory = NSTemporaryDirectory() + "beth-seen-" + UUID().uuidString
        return (InboxTriageStorage(paths: BethSupportPaths(directory: directory)), directory)
    }

    @Test func aNewEntryIsUnseen() {
        let store = InboxStore(now: { now })
        let entry = InboxFixtures.entry()
        #expect(!store.isSeen(entry))
        #expect(store.unseen([entry]).count == 1)
    }

    @Test func markingAnEntrySeenLowersTheCountButKeepsItListed() {
        let store = InboxStore(now: { now })
        let entries = [InboxFixtures.entry(id: "task:a"), InboxFixtures.entry(id: "task:b")]
        store.markSeen(entries[0])
        #expect(store.unseen(store.visible(entries)).map(\.id) == ["task:b"])
        #expect(store.visible(entries).count == 2)
    }

    @Test func aNewRevisionMakesASeenEntryUnseenAgain() {
        let store = InboxStore(now: { now })
        store.markSeen(InboxFixtures.entry(revision: "r1"))
        #expect(store.unseen([InboxFixtures.entry(revision: "r1")]).isEmpty)
        #expect(store.unseen([InboxFixtures.entry(revision: "r2")]).count == 1)
    }

    @Test func markingSeveralEntriesSeenAtOnceClearsThemAll() {
        let store = InboxStore(now: { now })
        let entries = (1...5).map { InboxFixtures.entry(id: "task:\($0)") }
        store.markSeen(entries)
        #expect(store.unseen(entries).isEmpty)
    }

    @Test func markingAnEntrySeenTwiceChangesNothing() {
        var clock = now
        let store = InboxStore(now: { clock })
        let entry = InboxFixtures.entry()
        store.markSeen(entry)
        let first = store.memory
        clock = now.addingTimeInterval(60)
        store.markSeen(entry)
        #expect(store.memory == first)
    }

    @Test func doneStillRemovesASeenEntryFromTheList() {
        let store = InboxStore(now: { now })
        let entry = InboxFixtures.entry()
        store.markSeen(entry)
        store.markDone(entry)
        #expect(store.visible([entry]).isEmpty)
    }

    @Test func aSeenEntryComesBackListedAndUnseenWhenDoneExpiresWithANewRevision() {
        let store = InboxStore(now: { now })
        store.markSeen(InboxFixtures.entry(revision: "r1"))
        store.markDone(InboxFixtures.entry(revision: "r1"))
        let changed = InboxFixtures.entry(revision: "r2")
        #expect(store.unseen(store.visible([changed])).count == 1)
    }

    @Test func seenMarksPersistAcrossStores() {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let entry = InboxFixtures.entry()
        InboxStore(storage: storage, now: { now }).loaded().markSeen(entry)
        let reloaded = InboxStore(storage: storage, now: { now }).loaded()
        #expect(reloaded.isSeen(entry))
        #expect(!reloaded.isSeen(InboxFixtures.entry(revision: "r2")))
    }

    @Test func seenMarksOlderThanThirtyDaysArePruned() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let entry = InboxFixtures.entry()
        InboxStore(storage: storage, now: { now }).loaded().markSeen(entry)
        let later = now.addingTimeInterval(InboxTriageStorage.retention + 60)
        #expect(!InboxStore(storage: storage, now: { later }).loaded().isSeen(entry))
    }

    @Test func aFileWithoutSeenMarksStillLoads() throws {
        let (storage, directory) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = BethSupportPaths(directory: directory).inboxTriage
        try Data(#"{"version":1,"records":{}}"#.utf8).write(to: URL(fileURLWithPath: path))
        #expect(try storage.load(now: now) == .empty)
    }
}
