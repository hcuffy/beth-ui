import Foundation
import Testing

@testable import BethCore

struct QuietHoursTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private func date(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: hour, minute: minute)) ?? .distantPast
    }

    private func quiet(_ hours: QuietHours, at hour: Int, _ minute: Int = 0) -> Bool {
        hours.isQuiet(at: date(hour, minute), calendar: calendar)
    }

    @Test func disabledIsNeverQuiet() {
        let hours = QuietHours(isEnabled: false, startMinute: 0, endMinute: 23 * 60)
        #expect(!quiet(hours, at: 12))
    }

    @Test func sameDayWindowIncludesStartAndExcludesEnd() {
        let hours = QuietHours(isEnabled: true, startMinute: 13 * 60, endMinute: 14 * 60)
        #expect(!quiet(hours, at: 12, 59))
        #expect(quiet(hours, at: 13))
        #expect(quiet(hours, at: 13, 59))
        #expect(!quiet(hours, at: 14))
    }

    @Test func windowCrossingMidnightCoversBothSides() {
        let hours = QuietHours(isEnabled: true, startMinute: 22 * 60, endMinute: 7 * 60)
        #expect(quiet(hours, at: 22))
        #expect(quiet(hours, at: 23, 59))
        #expect(quiet(hours, at: 0))
        #expect(quiet(hours, at: 6, 59))
        #expect(!quiet(hours, at: 7))
        #expect(!quiet(hours, at: 12))
        #expect(!quiet(hours, at: 21, 59))
    }

    @Test func equalStartAndEndMeansNoWindow() {
        let hours = QuietHours(isEnabled: true, startMinute: 8 * 60, endMinute: 8 * 60)
        #expect(!quiet(hours, at: 8))
        #expect(!quiet(hours, at: 3))
    }

    @Test func minutesAreClamped() {
        let hours = QuietHours(isEnabled: true, startMinute: -5, endMinute: 99_999)
        #expect(hours.startMinute == 0)
        #expect(hours.endMinute == QuietHours.minutesPerDay - 1)
    }

    @MainActor @Test func settingsPersistAndBuildTheWindow() throws {
        let defaults = try #require(UserDefaults(suiteName: "quiet-hours-\(UUID().uuidString)"))
        let settings = AppSettings(userDefaults: defaults)
        #expect(settings.quietHours == QuietHours(isEnabled: false))
        settings.quietHoursEnabled = true
        settings.quietHoursStartMinute = 21 * 60 + 30
        settings.quietHoursEndMinute = 6 * 60
        let reloaded = AppSettings(userDefaults: defaults)
        #expect(reloaded.quietHours == QuietHours(isEnabled: true, startMinute: 21 * 60 + 30, endMinute: 6 * 60))
    }

    @Test func muteSilencesUntilItsEnd() {
        let hours = QuietHours(isEnabled: false, mutedUntil: date(13))
        #expect(quiet(hours, at: 12, 59))
        #expect(!quiet(hours, at: 13))
        #expect(hours.isMuted(at: date(12)))
        #expect(!hours.isMuted(at: date(14)))
    }

    @Test func muteWithoutEndNeverExpires() {
        let hours = QuietHours(mutedUntil: MuteDuration.untilTurnedOff.end(from: date(12)))
        #expect(hours.isMuted(at: date(12).addingTimeInterval(86400 * 365)))
    }

    @Test func timedMuteEndsAfterItsDuration() {
        #expect(MuteDuration.oneHour.end(from: date(12)) == date(13))
        #expect(MuteDuration.fourHours.end(from: date(12)) == date(16))
    }
}
