import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusStoreFixture {
    let store: FocusStore
    let client: FakeFocusSlack
    let settings: AppSettings
    let suite: String
    let directory: String
    let reminders: ReminderLog

    static func make(storing: Bool = true, directory existing: String? = nil, suite existingSuite: String? = nil) throws -> FocusStoreFixture {
        let suite = existingSuite ?? "io.github.hcuffy.beth.tests.focus-\(UUID().uuidString)"
        let directory = existing ?? NSTemporaryDirectory() + "beth-focus-store-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let settings = AppSettings(userDefaults: defaults)
        let client = FakeFocusSlack()
        var dependencies = FocusStoreDependencies(
            makeClient: { client }, storage: storing ? FocusPendingStorage(paths: BethSupportPaths(directory: directory)) : nil)
        dependencies.now = { FocusFixtures.started }
        dependencies.timeZone = TimeZone(identifier: "UTC") ?? .current
        dependencies.activeInterval = .seconds(3600)
        dependencies.idleInterval = .seconds(3600)
        let store = FocusStore(settings: settings, dependencies: dependencies)
        let reminders = ReminderLog()
        store.onReminder = { reminders.items.append($0) }
        return FocusStoreFixture(store: store, client: client, settings: settings, suite: suite, directory: directory, reminders: reminders)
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

@MainActor
final class ReminderLog {
    var items: [FocusReminder] = []
}
