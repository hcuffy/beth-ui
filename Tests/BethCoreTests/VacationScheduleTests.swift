import Foundation
import Testing

@testable import BethCore

struct VacationScheduleTests {
    private let calendar = VacationFixtures.calendar

    @Test func theReturnDayEndsVacationAtTheStartOfThatDay() {
        let returnDay = VacationFixtures.returnDay(5)
        let start = VacationFixtures.day(5)
        #expect(!VacationSchedule.hasEnded(returnDay: returnDay, at: start.addingTimeInterval(-1), calendar: calendar))
        #expect(VacationSchedule.hasEnded(returnDay: returnDay, at: start, calendar: calendar))
        #expect(VacationSchedule.hasEnded(returnDay: returnDay, at: start.addingTimeInterval(3600), calendar: calendar))
    }

    @Test func aDateWithATimeOfDayBecomesItsCalendarDay() {
        let afternoon = VacationFixtures.day(5).addingTimeInterval(15 * 3600)
        let day = VacationReturnDay(date: afternoon, calendar: calendar)
        #expect(VacationSchedule.endsAt(returnDay: day, calendar: calendar) == VacationFixtures.day(5))
    }

    @Test func noReturnDayNeverEnds() {
        #expect(!VacationSchedule.hasEnded(returnDay: nil, at: VacationFixtures.day(4000), calendar: calendar))
    }

    @Test func theSameDayEndsAtMidnightOfWhereverYouAre() throws {
        let berlin = VacationSchedule.calendar(in: try #require(TimeZone(identifier: "Europe/Berlin")))
        let newYork = VacationSchedule.calendar(in: try #require(TimeZone(identifier: "America/New_York")))
        let day = VacationReturnDay(year: 2027, month: 1, day: 5)
        let berlinMidnight = try #require(ISO8601DateFormatter().date(from: "2027-01-04T23:00:00Z"))
        let newYorkMidnight = try #require(ISO8601DateFormatter().date(from: "2027-01-05T05:00:00Z"))
        #expect(day.startOfDay(in: berlin) == berlinMidnight)
        #expect(day.startOfDay(in: newYork) == newYorkMidnight)
        #expect(VacationSchedule.hasEnded(returnDay: day, at: berlinMidnight, calendar: berlin))
        #expect(!VacationSchedule.hasEnded(returnDay: day, at: berlinMidnight, calendar: newYork))
        #expect(VacationSchedule.hasEnded(returnDay: day, at: newYorkMidnight, calendar: newYork))
    }

    @Test func aDayPickedInOneZoneKeepsItsNumberInAnother() throws {
        let berlin = VacationSchedule.calendar(in: try #require(TimeZone(identifier: "Europe/Berlin")))
        let picked = try #require(ISO8601DateFormatter().date(from: "2027-01-04T23:00:00Z"))
        #expect(VacationReturnDay(date: picked, calendar: berlin) == VacationReturnDay(year: 2027, month: 1, day: 5))
        #expect(VacationReturnDay(date: picked, calendar: VacationFixtures.calendar) == VacationReturnDay(year: 2027, month: 1, day: 4))
    }

    @Test func storedValuesRoundTrip() {
        let day = VacationReturnDay(year: 2027, month: 1, day: 5)
        #expect(day.storedValue == "2027-01-05")
        #expect(VacationReturnDay(storedValue: day.storedValue) == day)
    }

    @Test func theEarliestReturnDayIsTomorrow() {
        #expect(VacationSchedule.earliestReturnDay(after: FocusFixtures.started, calendar: calendar) == VacationFixtures.returnDay(1))
        #expect(VacationSchedule.suggestedReturnDay(after: FocusFixtures.started, calendar: calendar) == VacationFixtures.returnDay(7))
    }
}
