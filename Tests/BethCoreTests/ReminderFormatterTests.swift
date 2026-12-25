import Foundation
import Testing

@testable import BethCore

struct ReminderFormatterTests {
    private let now = CalendarFixtures.reference
    private let formatter = ReminderFormatter(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)

    @MainActor @Test func defaultsFollowTheSystemTimeZone() {
        #expect(ReminderFormatter().timeZone == .autoupdatingCurrent)
        let source = FakeCalendarEventSource(state: .granted, accessResult: .granted)
        let dependencies = CalendarStoreDependencies(source: source, poster: RecordingReminderPoster())
        #expect(dependencies.calendar == .autoupdatingCurrent)
        #expect(dependencies.formatter.timeZone == .autoupdatingCurrent)
    }

    @Test func upcomingTitleUsesMinutes() {
        let event = CalendarFixtures.event("a", startingIn: 290)
        let title = formatter.title(for: ReminderDecision(event: event, kind: .upcoming), now: now)
        #expect(title == "Meeting a in 5 min")
    }

    @Test func startingNowTitle() {
        let event = CalendarFixtures.event("a", startingIn: -30)
        let title = formatter.title(for: ReminderDecision(event: event, kind: .startingNow), now: now)
        #expect(title == "Meeting a starting now")
    }

    @Test func upcomingThatAlreadyStartedSaysStartingNow() {
        let event = CalendarFixtures.event("a", startingIn: -1)
        #expect(formatter.title(for: ReminderDecision(event: event, kind: .upcoming), now: now) == "Meeting a starting now")
    }

    @Test func relativeLabels() {
        #expect(formatter.relativeLabel(for: CalendarFixtures.event("a", startingIn: 0), now: now) == "now")
        #expect(formatter.relativeLabel(for: CalendarFixtures.event("a", startingIn: 61), now: now) == "in 2 min")
        #expect(formatter.relativeLabel(for: CalendarFixtures.event("a", startingIn: 3600), now: now) == "in 1 h")
        #expect(formatter.relativeLabel(for: CalendarFixtures.event("a", startingIn: 4500), now: now) == "in 1 h 15 min")
    }

    @Test func bodyHasTimeRangeAndCalendarName() {
        let event = CalendarFixtures.event("a", startingIn: 0, duration: 1800)
        let body = formatter.body(for: event)
        #expect(body.hasSuffix(" · Work"))
        #expect(body.contains(" – "))
        #expect(body.contains(formatter.time(event.startDate)))
    }

    @Test func emptyTitleFallsBack() {
        let base = CalendarFixtures.event("a", startingIn: 100)
        let untitled = CalendarEvent(
            eventIdentifier: "x", title: "  ", startDate: base.startDate, endDate: base.endDate, isAllDay: false, isCancelled: false,
            isDeclined: false, calendar: base.calendar, location: nil, notes: nil, url: nil, attendeeCount: 0)
        #expect(untitled.displayTitle == "Untitled meeting")
    }
}
