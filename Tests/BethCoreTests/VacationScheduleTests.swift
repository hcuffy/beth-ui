import Foundation
import Testing

@testable import BethCore

struct VacationScheduleTests {
    private let calendar = VacationFixtures.calendar

    @Test func theReturnDateEndsVacationAtTheStartOfThatDay() {
        let returnDate = VacationFixtures.day(5)
        let lastMoment = returnDate.addingTimeInterval(-1)
        #expect(!VacationSchedule.hasEnded(returnDate: returnDate, at: lastMoment, calendar: calendar))
        #expect(VacationSchedule.hasEnded(returnDate: returnDate, at: returnDate, calendar: calendar))
        #expect(VacationSchedule.hasEnded(returnDate: returnDate, at: returnDate.addingTimeInterval(3600), calendar: calendar))
    }

    @Test func aReturnDateWithATimeOfDayStillEndsAtMidnight() {
        let afternoon = VacationFixtures.day(5).addingTimeInterval(15 * 3600)
        #expect(VacationSchedule.endsAt(returnDate: afternoon, calendar: calendar) == VacationFixtures.day(5))
    }

    @Test func noReturnDateNeverEnds() {
        #expect(!VacationSchedule.hasEnded(returnDate: nil, at: VacationFixtures.day(4000), calendar: calendar))
    }

    @Test func theTimeZoneDecidesWhereMidnightIs() throws {
        let berlin = VacationSchedule.calendar(in: try #require(TimeZone(identifier: "Europe/Berlin")))
        let returnDate = berlin.startOfDay(for: VacationFixtures.day(5))
        #expect(!VacationSchedule.hasEnded(returnDate: returnDate, at: returnDate.addingTimeInterval(-60), calendar: berlin))
        #expect(VacationSchedule.hasEnded(returnDate: returnDate, at: returnDate, calendar: berlin))
        #expect(returnDate != VacationFixtures.day(5))
    }

    @Test func theEarliestReturnDateIsTomorrow() {
        #expect(VacationSchedule.earliestReturnDate(after: FocusFixtures.started, calendar: calendar) == VacationFixtures.day(1))
        #expect(VacationSchedule.suggestedReturnDate(after: FocusFixtures.started, calendar: calendar) == VacationFixtures.day(7))
    }
}
