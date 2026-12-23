import Foundation
import Testing

@testable import BethCore

@MainActor
final class CalendarClockBox {
    var date: Date

    init(_ date: Date) { self.date = date }
}

struct CalendarSupervision {
    var supervisor: FeatureSupervisor?
    var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
}

@MainActor
struct CalendarHarness {
    let store: CalendarStore
    let source: FakeCalendarEventSource
    let poster: RecordingReminderPoster
    let settings: AppSettings
    let clock: CalendarClockBox

    static func make(
        state: CalendarAccessState = .granted, accessResult: CalendarAccessState = .granted, supervision: CalendarSupervision = CalendarSupervision()
    ) throws -> CalendarHarness {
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
        dependencies.changeDebounce = .milliseconds(30)
        dependencies.supervisor = supervision.supervisor
        dependencies.sleep = supervision.sleep
        dependencies.formatter = ReminderFormatter(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
        let store = CalendarStore(dependencies: dependencies, settings: settings)
        return CalendarHarness(store: store, source: source, poster: poster, settings: settings, clock: clock)
    }
}
