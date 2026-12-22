import Foundation
import Testing

@testable import BethCore

@MainActor
struct InboxStoreTests {
    private let now = InboxFixtures.base

    @Test func doneHidesUntilTheRevisionChanges() {
        let store = InboxStore(now: { now })
        let entry = InboxFixtures.entry(revision: "r1")
        store.markDone(entry)
        #expect(store.visible([entry]).isEmpty)
        #expect(store.visible([InboxFixtures.entry(revision: "r2")]).count == 1)
    }

    @Test func snoozeHidesUntilExpiry() {
        var clock = now
        let store = InboxStore(now: { clock })
        let entry = InboxFixtures.entry()
        store.snooze(entry, until: now.addingTimeInterval(3600))
        #expect(store.visible([entry]).isEmpty)
        clock = now.addingTimeInterval(3601)
        #expect(store.visible([entry]).count == 1)
    }

    @Test func restoreBringsAnEntryBack() {
        let store = InboxStore(now: { now })
        let entry = InboxFixtures.entry()
        store.markDone(entry)
        store.restore(id: entry.id)
        #expect(store.visible([entry]).count == 1)
    }

    @Test func choicesPersistAcrossStores() {
        let directory = SessionFixtures.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let storage = InboxTriageStorage(paths: BethSupportPaths(directory: directory))
        let entry = InboxFixtures.entry()
        InboxStore(storage: storage, now: { now }).loaded().markDone(entry)
        #expect(InboxStore(storage: storage, now: { now }).loaded().visible([entry]).isEmpty)
    }

    @Test func oneHourAddsSixtyMinutes() {
        #expect(InboxSnooze.oneHour(from: now) == now.addingTimeInterval(3600))
    }

    @Test func tomorrowMorningIsNineTheNextDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 22, minute: 15)))
        let expected = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: 9)))
        #expect(InboxSnooze.tomorrowMorning(from: evening, calendar: calendar) == expected)
        let morning = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 6)))
        #expect(InboxSnooze.tomorrowMorning(from: morning, calendar: calendar) == expected)
    }
}
