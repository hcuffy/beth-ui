import Foundation
import Testing

@testable import BethCore

@MainActor
struct CalendarSettingsPersistenceTests {
    private func makeUserDefaults(name: String) throws -> UserDefaults {
        let suiteName = "io.github.hcuffy.beth.tests.calendarSettings.\(name)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)
        return userDefaults
    }

    @Test func defaults() throws {
        let settings = AppSettings(userDefaults: try makeUserDefaults(name: "defaults"))
        #expect(!settings.calendarRemindersEnabled)
        #expect(settings.calendarLeadMinutes == 5)
        #expect(!settings.calendarTimeSensitive)
        #expect(settings.excludedCalendarIds.isEmpty)
    }

    @Test func valuesPersist() throws {
        let userDefaults = try makeUserDefaults(name: "persist")
        let settings = AppSettings(userDefaults: userDefaults)
        settings.calendarRemindersEnabled = true
        settings.calendarLeadMinutes = 10
        settings.calendarTimeSensitive = true
        settings.excludedCalendarIds = ["b", "a"]
        let reloaded = AppSettings(userDefaults: userDefaults)
        #expect(reloaded.calendarRemindersEnabled)
        #expect(reloaded.calendarLeadMinutes == 10)
        #expect(reloaded.calendarTimeSensitive)
        #expect(reloaded.excludedCalendarIds == ["a", "b"])
    }

    @Test func invalidLeadTimeFallsBackToDefault() throws {
        let userDefaults = try makeUserDefaults(name: "invalid")
        userDefaults.set(7, forKey: AppSettings.calendarLeadMinutesKey)
        #expect(AppSettings(userDefaults: userDefaults).calendarLeadMinutes == 5)
    }
}
