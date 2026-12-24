import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationSettingsPersistenceTests {
    private func defaults(_ suite: String) throws -> UserDefaults {
        try #require(UserDefaults(suiteName: suite))
    }

    @Test func vacationModeIsOffByDefault() throws {
        let suite = "io.github.hcuffy.beth.tests.vacation-defaults-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let settings = VacationSettings(userDefaults: try defaults(suite))
        #expect(!settings.isEnabled)
        #expect(!settings.returnDateEnabled)
        #expect(settings.returnDate == nil)
        #expect(settings.customMessage == nil)
        #expect(settings.effectiveReturnDate == nil)
    }

    @Test func theToggleSurvivesARestart() throws {
        let suite = "io.github.hcuffy.beth.tests.vacation-toggle-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let first = AppSettings(userDefaults: try defaults(suite))
        first.vacation.isEnabled = true
        #expect(AppSettings(userDefaults: try defaults(suite)).vacation.isEnabled)
        first.vacation.isEnabled = false
        #expect(!AppSettings(userDefaults: try defaults(suite)).vacation.isEnabled)
    }

    @Test func messageAndReturnDateSurviveARestart() throws {
        let suite = "io.github.hcuffy.beth.tests.vacation-fields-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let first = VacationSettings(userDefaults: try defaults(suite))
        let date = VacationFixtures.day(10)
        first.message = "  Out until later.  "
        first.returnDate = date
        first.returnDateEnabled = true
        let second = VacationSettings(userDefaults: try defaults(suite))
        #expect(second.message == "  Out until later.  ")
        #expect(second.customMessage == "Out until later.")
        #expect(second.returnDate == date)
        #expect(second.effectiveReturnDate == date)
    }

    @Test func aDisabledReturnDateIsIgnored() throws {
        let suite = "io.github.hcuffy.beth.tests.vacation-ignored-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let settings = VacationSettings(userDefaults: try defaults(suite))
        settings.returnDate = VacationFixtures.day(10)
        settings.returnDateEnabled = false
        #expect(settings.effectiveReturnDate == nil)
        #expect(!settings.hasEnded(at: VacationFixtures.day(30), calendar: VacationFixtures.calendar))
    }

    @Test func theMessageIsCutAtTheLimitAndResets() throws {
        let suite = "io.github.hcuffy.beth.tests.vacation-limit-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let settings = VacationSettings(userDefaults: try defaults(suite))
        settings.message = String(repeating: "a", count: VacationReplyTemplate.maximumLength + 40)
        #expect(settings.message.count == VacationReplyTemplate.maximumLength)
        settings.resetMessage()
        #expect(settings.customMessage == nil)
    }

    @Test func turningTheReturnDateOnPicksAFutureDay() throws {
        let suite = "io.github.hcuffy.beth.tests.vacation-pick-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let settings = VacationSettings(userDefaults: try defaults(suite))
        let now = FocusFixtures.started
        settings.setReturnDateEnabled(true, now: now, calendar: VacationFixtures.calendar)
        #expect(settings.returnDateEnabled)
        #expect(settings.returnDate == VacationFixtures.day(7))
        settings.returnDate = VacationFixtures.day(-3)
        settings.setReturnDateEnabled(true, now: now, calendar: VacationFixtures.calendar)
        #expect(settings.returnDate == VacationFixtures.day(7))
    }
}
