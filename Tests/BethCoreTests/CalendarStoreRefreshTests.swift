import Foundation
import Testing

@testable import BethCore

@MainActor
struct CalendarStoreRefreshTests {
    @Test func burstOfChangesCoalescesIntoOneRefresh() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        let beforeBurst = harness.source.snapshotCount
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        for _ in 0..<8 { harness.source.emitChange() }
        for _ in 0..<100 where harness.store.events.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        await harness.store.settle()
        #expect(harness.store.events.count == 1)
        #expect(harness.source.snapshotCount == beforeBurst + 1)
    }

    @Test func stoppingDiscardsAFetchThatWasStillRunning() async throws {
        let harness = try CalendarHarness.make()
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        harness.source.snapshotDelay = .milliseconds(200)
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        #expect(await waitUntil { harness.source.snapshotCount >= 1 })
        harness.store.stop()
        try await Task.sleep(for: .milliseconds(300))
        await harness.store.settle()
        #expect(harness.store.events.isEmpty)
        #expect(harness.store.calendars.isEmpty)
    }

    @Test func overlappingRefreshesRunOneAtATimeAndTheNewestWins() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        harness.source.storedEvents = [CalendarFixtures.event("old", startingIn: 3000)]
        harness.source.snapshotDelay = .milliseconds(150)
        let slow = Task { await harness.store.refresh() }
        #expect(await waitUntil { harness.source.snapshotCount >= 2 })
        harness.source.storedEvents = [CalendarFixtures.event("new", startingIn: 3000)]
        harness.source.snapshotDelay = .zero
        async let second: Void = harness.store.refresh()
        async let third: Void = harness.store.refresh()
        _ = await (second, third)
        await slow.value
        #expect(harness.store.events.map(\.eventIdentifier) == ["new"])
        #expect(harness.source.peakInFlightSnapshots == 1)
    }
}
