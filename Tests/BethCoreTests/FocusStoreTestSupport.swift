import Foundation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct FocusSupervision {
    var supervisor: FeatureSupervisor?
    var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    var activeInterval = Duration.seconds(3600)
    var idleInterval = Duration.seconds(3600)
}

@MainActor
struct FocusStoreFixture {
    let store: FocusStore
    let client: FakeFocusSlack
    let settings: AppSettings
    let suite: String
    let directory: String
    let reminders: ReminderLog
    let clock: FocusTestClock

    static func make(
        storing: Bool = true, directory existing: String? = nil, suite existingSuite: String? = nil,
        supervision: FocusSupervision = FocusSupervision()
    ) throws -> FocusStoreFixture {
        let suite = existingSuite ?? "io.github.hcuffy.beth.tests.focus-\(UUID().uuidString)"
        let directory = existing ?? NSTemporaryDirectory() + "beth-focus-store-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let settings = AppSettings(userDefaults: defaults)
        settings.focusIncludesTaskName = true
        let client = FakeFocusSlack()
        let clock = FocusTestClock()
        var dependencies = FocusStoreDependencies(
            makeClient: { client }, storage: storing ? FocusPendingStorage(paths: BethSupportPaths(directory: directory)) : nil)
        dependencies.now = { clock.now }
        dependencies.timeZone = TimeZone(identifier: "UTC") ?? .current
        dependencies.locale = Locale(identifier: "en_GB")
        dependencies.activeInterval = supervision.activeInterval
        dependencies.idleInterval = supervision.idleInterval
        dependencies.supervisor = supervision.supervisor
        dependencies.sleep = supervision.sleep
        let store = FocusStore(settings: settings, dependencies: dependencies)
        let reminders = ReminderLog()
        store.onReminder = { reminders.items.append($0) }
        return FocusStoreFixture(
            store: store, client: client, settings: settings, suite: suite, directory: directory, reminders: reminders, clock: clock)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(atPath: directory)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    func receive(_ task: String, startingAt offset: TimeInterval = 0) async {
        let timer = TMetricTimer(taskName: task, startTime: FocusFixtures.started.addingTimeInterval(offset))
        await store.receive(.running(timer))
    }

    func incoming(_ ts: String, in channel: String = "D000A", from user: String = "U000A") {
        client.add(FocusFixtures.message(ts, from: user), to: channel)
    }
}

final class FocusTestClock: Sendable {
    private let current = Mutex(FocusFixtures.started)

    var now: Date { current.withLock { $0 } }

    func advance(by seconds: TimeInterval) {
        current.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

@MainActor
final class ReminderLog {
    var items: [FocusReminder] = []
}
