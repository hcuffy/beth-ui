import Foundation
import Testing

@testable import BethCore

@MainActor
struct CalendarStoreTests {
    @Test func enablingRequestsAccessAndStarts() async throws {
        let harness = try CalendarHarness.make(state: .notDetermined)
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        await harness.store.setRemindersEnabled(true)
        await harness.store.settle()
        defer { harness.store.stop() }
        #expect(harness.source.requestCount == 1)
        #expect(harness.settings.calendarRemindersEnabled)
        #expect(harness.store.isRunning)
        #expect(harness.store.events.count == 1)
    }

    @Test func deniedAccessKeepsFeatureOff() async throws {
        let harness = try CalendarHarness.make(state: .notDetermined, accessResult: .denied)
        await harness.store.setRemindersEnabled(true)
        #expect(!harness.settings.calendarRemindersEnabled)
        #expect(!harness.store.isRunning)
        #expect(harness.store.accessState == .denied)
    }

    @Test func launchNeverRequestsAccess() async throws {
        let harness = try CalendarHarness.make(state: .notDetermined)
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        #expect(harness.source.requestCount == 0)
        #expect(!harness.store.isRunning)
    }

    @Test func launchStartsWhenEnabledAndGranted() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        harness.store.startIfEnabled()
        await harness.store.settle()
        #expect(!harness.store.isRunning)
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        #expect(harness.store.isRunning)
    }

    @Test func postsReminderWithJoinLinkAndTimeSensitiveFlag() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        let base = CalendarFixtures.event("a", startingIn: 280)
        harness.source.storedEvents = [
            CalendarEvent(
                eventIdentifier: "a", title: "Planning", startDate: base.startDate, endDate: base.endDate, isAllDay: false,
                isCancelled: false, isDeclined: false, calendar: base.calendar, location: "https://example.zoom.us/j/42", notes: nil,
                url: nil, attendeeCount: 3)
        ]
        harness.settings.calendarRemindersEnabled = true
        harness.settings.calendarTimeSensitive = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        let reminder = try #require(harness.poster.posted.first)
        #expect(reminder.title == "Planning in 5 min")
        #expect(reminder.body.hasSuffix(" · Work"))
        #expect(reminder.joinUrl?.absoluteString == "https://example.zoom.us/j/42")
        #expect(reminder.isTimeSensitive)
        harness.store.evaluateReminders()
        #expect(harness.poster.posted.count == 1)
    }

    @Test func leadTimeSettingIsRespected() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 420)]
        harness.settings.calendarRemindersEnabled = true
        harness.settings.calendarLeadMinutes = 5
        harness.store.startIfEnabled()
        await harness.store.settle()
        #expect(harness.poster.posted.isEmpty)
        harness.settings.calendarLeadMinutes = 10
        harness.store.evaluateReminders()
        #expect(harness.poster.posted.count == 1)
    }

    @Test func untickedCalendarGetsNoReminder() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 100)]
        harness.settings.calendarRemindersEnabled = true
        harness.store.setCalendar("work", isIncluded: false)
        harness.store.startIfEnabled()
        await harness.store.settle()
        #expect(harness.poster.posted.isEmpty)
        #expect(harness.store.events.isEmpty)
        #expect(!harness.store.isCalendarIncluded("work"))
    }

    @Test func movedEventWithdrawsAndRepostsLater() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        let original = CalendarFixtures.event("a", startingIn: 200)
        harness.source.storedEvents = [original]
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 2000)]
        await harness.store.refresh()
        harness.store.evaluateReminders()
        #expect(harness.poster.withdrawn == [original.occurrenceKey])
        harness.clock.date = CalendarFixtures.reference.addingTimeInterval(1800)
        await harness.store.tick()
        #expect(harness.poster.posted.count == 2)
    }

    @Test func snoozeRepostsAfterOneMinute() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        let event = CalendarFixtures.event("a", startingIn: 200)
        harness.source.storedEvents = [event]
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        harness.store.snooze(key: event.occurrenceKey)
        harness.clock.date = CalendarFixtures.reference.addingTimeInterval(30)
        harness.store.evaluateReminders()
        #expect(harness.poster.posted.count == 1)
        harness.clock.date = CalendarFixtures.reference.addingTimeInterval(61)
        harness.store.evaluateReminders()
        #expect(harness.poster.posted.count == 2)
    }

    @Test func wakeSkipsStaleMeetingsButShowsRecentStart() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        harness.source.storedEvents = [
            CalendarFixtures.event("old", startingIn: -900),
            CalendarFixtures.event("recent", startingIn: -60),
        ]
        harness.store.handleWake()
        await harness.store.settle()
        #expect(harness.poster.posted.map(\.title) == ["Meeting recent starting now"])
    }

    @Test func disablingStopsAndClears() async throws {
        let harness = try CalendarHarness.make()
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        await harness.store.setRemindersEnabled(true)
        await harness.store.setRemindersEnabled(false)
        #expect(!harness.store.isRunning)
        #expect(!harness.settings.calendarRemindersEnabled)
        #expect(harness.store.events.isEmpty)
    }

    @Test func calendarChangeStreamTriggersRefresh() async throws {
        let harness = try CalendarHarness.make()
        defer { harness.store.stop() }
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        harness.source.emitChange()
        for _ in 0..<100 where harness.store.events.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(harness.store.events.count == 1)
    }

    @Test func revokedAccessStopsTheStore() async throws {
        let harness = try CalendarHarness.make()
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        await harness.store.settle()
        harness.source.state = .denied
        harness.store.refreshAccessState()
        #expect(!harness.store.isRunning)
        #expect(harness.store.accessState == .denied)
    }
}
