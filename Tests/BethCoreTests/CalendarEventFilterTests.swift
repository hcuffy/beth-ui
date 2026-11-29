import Foundation
import Testing

@testable import BethCore

struct CalendarEventFilterTests {
    @Test func dropsAllDayCancelledAndDeclined() {
        let base = CalendarFixtures.event("a", startingIn: 100)
        let events = [
            base,
            CalendarFixtures.event(CalendarFixtures.event("b", startingIn: 100), flags: (true, false, false)),
            CalendarFixtures.event(CalendarFixtures.event("c", startingIn: 100), flags: (false, true, false)),
            CalendarFixtures.event(CalendarFixtures.event("d", startingIn: 100), flags: (false, false, true)),
        ]
        #expect(CalendarEventFilter.visible(events, excludingCalendars: []) == [base])
    }

    @Test func dropsUntickedCalendars() {
        let work = CalendarFixtures.event("a", startingIn: 100)
        let personal = CalendarFixtures.event(CalendarFixtures.event("b", startingIn: 200), in: CalendarFixtures.personalCalendar)
        #expect(CalendarEventFilter.visible([work, personal], excludingCalendars: ["personal"]) == [work])
        #expect(CalendarEventFilter.visible([work, personal], excludingCalendars: []).count == 2)
    }

    @Test func sortsByStartAndRemovesDuplicates() {
        let late = CalendarFixtures.event("late", startingIn: 500)
        let early = CalendarFixtures.event("early", startingIn: 100)
        #expect(CalendarEventFilter.visible([late, early, early], excludingCalendars: []) == [early, late])
    }

    @Test func groupsCalendarsBySource() {
        let calendars = [
            CalendarFixtures.personalCalendar,
            CalendarFixtures.workCalendar,
            CalendarInfo(id: "team", title: "Team", sourceTitle: "Example Exchange", color: .gray),
        ]
        let groups = CalendarInfo.grouped(calendars)
        #expect(groups.map(\.sourceTitle) == ["Example Exchange", "Example Google"])
        #expect(groups[0].calendars.map(\.id) == ["team", "work"])
    }
}
