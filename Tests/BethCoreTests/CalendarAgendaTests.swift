import Foundation
import Testing

@testable import BethCore

struct CalendarAgendaTests {
    private let calendar = CalendarFixtures.utcCalendar
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func agenda(_ events: [CalendarEvent]) -> CalendarAgenda {
        CalendarAgenda(events: events, now: now, calendar: calendar)
    }

    @Test func nextMeetingWithinSixtyMinutes() {
        let soon = CalendarFixtures.event("soon", startingIn: 3000, from: now)
        let far = CalendarFixtures.event("far", startingIn: 4000, from: now)
        #expect(agenda([soon, far]).nextMeeting == soon)
        #expect(agenda([far]).nextMeeting == nil)
    }

    @Test func inProgressMeetingIsNext() {
        let running = CalendarFixtures.event("running", startingIn: -600, from: now)
        #expect(agenda([running]).nextMeeting == running)
    }

    @Test func endedMeetingIsNotNext() {
        let ended = CalendarFixtures.event("ended", startingIn: -4000, from: now)
        #expect(agenda([ended]).nextMeeting == nil)
    }

    @Test func remainingTodayIsLimitedAndSkipsNext() {
        let startOfDay = calendar.startOfDay(for: now)
        let remainingSeconds = startOfDay.addingTimeInterval(86400).timeIntervalSince(now)
        let events = (1...8).map { CalendarFixtures.event("e\($0)", startingIn: Double($0) * 60, from: now) }
        let result = agenda(events).remainingToday(limit: 5)
        #expect(result.map(\.eventIdentifier) == ["e2", "e3", "e4", "e5", "e6"])
        let tomorrow = CalendarFixtures.event("t", startingIn: remainingSeconds + 60, from: now)
        #expect(agenda([tomorrow]).remainingToday(limit: 5).isEmpty)
    }

    @Test func daysCoverTodayAndTomorrow() {
        let startOfDay = calendar.startOfDay(for: now)
        let tomorrowStart = startOfDay.addingTimeInterval(86400)
        let today = CalendarFixtures.event("today", startingIn: 60, from: now)
        let tomorrow = CalendarFixtures.event("tomorrow", startingIn: tomorrowStart.timeIntervalSince(now) + 3600, from: now)
        let later = CalendarFixtures.event("later", startingIn: tomorrowStart.timeIntervalSince(now) + 90000, from: now)
        let days = agenda([today, tomorrow, later]).days
        #expect(days.map(\.dayOffset) == [0, 1])
        #expect(days[0].events == [today])
        #expect(days[1].events == [tomorrow])
    }
}
