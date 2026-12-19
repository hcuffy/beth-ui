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

    @Test func eventFetchRunsOffTheMainThread() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        #expect(harness.source.snapshotCount >= 1)
        #expect(!harness.source.snapshotRanOnMainThread)
    }

    @Test func stoppingDiscardsAFetchThatWasStillRunning() async throws {
        let harness = try CalendarHarness.make()
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        harness.store.stop()
        await harness.store.settle()
        #expect(harness.store.events.isEmpty)
    }
}
