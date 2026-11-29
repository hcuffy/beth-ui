import Foundation
import Testing

@testable import BethCore

@MainActor
final class CalendarClockBox {
    var date: Date

    init(_ date: Date) { self.date = date }
}

@MainActor
struct CalendarStoreTests {
    private struct Harness {
        let store: CalendarStore
        let source: FakeCalendarEventSource
        let poster: RecordingReminderPoster
        let settings: AppSettings
        let clock: CalendarClockBox
    }

    private func makeHarness(state: CalendarAccessState = .granted, accessResult: CalendarAccessState = .granted) throws -> Harness {
        let suiteName = "io.github.hcuffy.beth.tests.calendarStore.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)
        let settings = AppSettings(userDefaults: userDefaults)
        let source = FakeCalendarEventSource(state: state, accessResult: accessResult)
        let poster = RecordingReminderPoster()
        let clock = CalendarClockBox(CalendarFixtures.reference)
        var dependencies = CalendarStoreDependencies(source: source, poster: poster)
        dependencies.now = { clock.date }
        dependencies.calendar = CalendarFixtures.utcCalendar
        dependencies.formatter = ReminderFormatter(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        let store = CalendarStore(dependencies: dependencies, settings: settings)
        return Harness(store: store, source: source, poster: poster, settings: settings, clock: clock)
    }

    @Test func enablingRequestsAccessAndStarts() async throws {
        let harness = try makeHarness(state: .notDetermined)
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        await harness.store.setRemindersEnabled(true)
        defer { harness.store.stop() }
        #expect(harness.source.requestCount == 1)
        #expect(harness.settings.calendarRemindersEnabled)
        #expect(harness.store.isRunning)
        #expect(harness.store.events.count == 1)
    }

    @Test func deniedAccessKeepsFeatureOff() async throws {
        let harness = try makeHarness(state: .notDetermined, accessResult: .denied)
        await harness.store.setRemindersEnabled(true)
        #expect(!harness.settings.calendarRemindersEnabled)
        #expect(!harness.store.isRunning)
        #expect(harness.store.accessState == .denied)
    }

    @Test func launchNeverRequestsAccess() throws {
        let harness = try makeHarness(state: .notDetermined)
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        #expect(harness.source.requestCount == 0)
        #expect(!harness.store.isRunning)
    }

    @Test func launchStartsWhenEnabledAndGranted() throws {
        let harness = try makeHarness()
        defer { harness.store.stop() }
        harness.store.startIfEnabled()
        #expect(!harness.store.isRunning)
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        #expect(harness.store.isRunning)
    }

    @Test func postsReminderWithJoinLinkAndTimeSensitiveFlag() throws {
        let harness = try makeHarness()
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
        let reminder = try #require(harness.poster.posted.first)
        #expect(reminder.title == "Planning in 5 min")
        #expect(reminder.body.hasSuffix(" · Work"))
        #expect(reminder.joinUrl?.absoluteString == "https://example.zoom.us/j/42")
        #expect(reminder.isTimeSensitive)
        harness.store.evaluateReminders()
        #expect(harness.poster.posted.count == 1)
    }

    @Test func leadTimeSettingIsRespected() throws {
        let harness = try makeHarness()
        defer { harness.store.stop() }
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 420)]
        harness.settings.calendarRemindersEnabled = true
        harness.settings.calendarLeadMinutes = 5
        harness.store.startIfEnabled()
        #expect(harness.poster.posted.isEmpty)
        harness.settings.calendarLeadMinutes = 10
        harness.store.evaluateReminders()
        #expect(harness.poster.posted.count == 1)
    }

    @Test func untickedCalendarGetsNoReminder() throws {
        let harness = try makeHarness()
        defer { harness.store.stop() }
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 100)]
        harness.settings.calendarRemindersEnabled = true
        harness.store.setCalendar("work", isIncluded: false)
        harness.store.startIfEnabled()
        #expect(harness.poster.posted.isEmpty)
        #expect(harness.store.events.isEmpty)
        #expect(!harness.store.isCalendarIncluded("work"))
    }

    @Test func movedEventWithdrawsAndRepostsLater() throws {
        let harness = try makeHarness()
        defer { harness.store.stop() }
        let original = CalendarFixtures.event("a", startingIn: 200)
        harness.source.storedEvents = [original]
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 2000)]
        harness.store.handleChange()
        #expect(harness.poster.withdrawn == [original.occurrenceKey])
        harness.clock.date = CalendarFixtures.reference.addingTimeInterval(1800)
        harness.store.tick()
        #expect(harness.poster.posted.count == 2)
    }

    @Test func snoozeRepostsAfterOneMinute() throws {
        let harness = try makeHarness()
        defer { harness.store.stop() }
        let event = CalendarFixtures.event("a", startingIn: 200)
        harness.source.storedEvents = [event]
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        harness.store.snooze(key: event.occurrenceKey)
        harness.clock.date = CalendarFixtures.reference.addingTimeInterval(30)
        harness.store.evaluateReminders()
        #expect(harness.poster.posted.count == 1)
        harness.clock.date = CalendarFixtures.reference.addingTimeInterval(61)
        harness.store.evaluateReminders()
        #expect(harness.poster.posted.count == 2)
    }

    @Test func wakeSkipsStaleMeetingsButShowsRecentStart() throws {
        let harness = try makeHarness()
        defer { harness.store.stop() }
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        harness.source.storedEvents = [
            CalendarFixtures.event("old", startingIn: -900),
            CalendarFixtures.event("recent", startingIn: -60),
        ]
        harness.store.handleWake()
        #expect(harness.poster.posted.map(\.title) == ["Meeting recent starting now"])
    }

    @Test func disablingStopsAndClears() async throws {
        let harness = try makeHarness()
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        await harness.store.setRemindersEnabled(true)
        await harness.store.setRemindersEnabled(false)
        #expect(!harness.store.isRunning)
        #expect(!harness.settings.calendarRemindersEnabled)
        #expect(harness.store.events.isEmpty)
    }

    @Test func calendarChangeStreamTriggersRefresh() async throws {
        let harness = try makeHarness()
        defer { harness.store.stop() }
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        harness.source.storedEvents = [CalendarFixtures.event("a", startingIn: 3000)]
        harness.source.emitChange()
        for _ in 0..<100 where harness.store.events.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(harness.store.events.count == 1)
    }

    @Test func revokedAccessStopsTheStore() throws {
        let harness = try makeHarness()
        harness.settings.calendarRemindersEnabled = true
        harness.store.startIfEnabled()
        harness.source.state = .denied
        harness.store.refreshAccessState()
        #expect(!harness.store.isRunning)
        #expect(harness.store.accessState == .denied)
    }
}
