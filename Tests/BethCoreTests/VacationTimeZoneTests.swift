import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationTimeZoneTests {
    private let berlin = TimeZone(identifier: "Europe/Berlin") ?? .current
    private let newYork = TimeZone(identifier: "America/New_York") ?? .current

    private func instant(_ text: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: text))
    }

    private func fixture(pickedInBerlin pickedAt: String) throws -> VacationStoreFixture {
        let fixture = try VacationStoreFixture.make(timeZone: newYork)
        let picked = try instant(pickedAt)
        fixture.settings.vacation.returnDay = VacationReturnDay(date: picked, calendar: VacationSchedule.calendar(in: berlin))
        fixture.settings.vacation.returnDateEnabled = true
        return fixture
    }

    private func move(_ fixture: VacationStoreFixture, to text: String) throws {
        fixture.clock.advance(by: try instant(text).timeIntervalSince(fixture.clock.now))
    }

    @Test func aDayPickedInBerlinStaysTheSameDayInNewYork() throws {
        let fixture = try fixture(pickedInBerlin: "2027-01-04T23:00:00Z")
        defer { fixture.cleanUp() }
        #expect(fixture.settings.vacation.returnDay == VacationReturnDay(year: 2027, month: 1, day: 5))
        try move(fixture, to: "2027-01-01T12:00:00Z")
        #expect(fixture.store.returnDate == (try instant("2027-01-05T05:00:00Z")))
    }

    @Test func theReplyNamesTheDayThatWasPickedNotTheDayInTheNewZone() throws {
        let fixture = try fixture(pickedInBerlin: "2027-01-04T23:00:00Z")
        defer { fixture.cleanUp() }
        #expect(fixture.store.replyPreview == "I'm currently on vacation and away from Slack. I'll be back on Tuesday, 5 January 2027.")
        #expect(fixture.store.returnDateText == "Tuesday, 5 January 2027")
    }

    @Test func vacationEndsAtMidnightInTheZoneYouAreIn() async throws {
        let fixture = try fixture(pickedInBerlin: "2027-01-04T23:00:00Z")
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        try move(fixture, to: "2027-01-01T12:00:00Z")
        fixture.store.setEnabled(true)
        try move(fixture, to: "2027-01-04T23:30:00Z")
        fixture.incoming("1798846300.000100")
        await fixture.store.poll()
        #expect(fixture.store.isEnabled)
        #expect(fixture.client.posts.map(\.text) == ["I'm currently on vacation and away from Slack. I'll be back on Tuesday, 5 January 2027."])
        try move(fixture, to: "2027-01-05T04:59:59Z")
        await fixture.store.poll()
        #expect(fixture.store.isEnabled)
        try move(fixture, to: "2027-01-05T05:00:00Z")
        await fixture.store.poll()
        #expect(!fixture.store.isEnabled)
    }

    @Test func theSameDayEndedAnHourLaterInBerlinTerms() throws {
        let fixture = try fixture(pickedInBerlin: "2027-01-04T23:00:00Z")
        defer { fixture.cleanUp() }
        try move(fixture, to: "2027-01-04T23:30:00Z")
        #expect(fixture.store.canEnable)
        try move(fixture, to: "2027-01-05T05:00:00Z")
        #expect(!fixture.store.canEnable)
    }
}
