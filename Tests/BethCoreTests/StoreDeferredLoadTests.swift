import Foundation
import Testing

@testable import BethCore

@MainActor
struct StoreDeferredLoadTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("beth-deferred-\(UUID().uuidString)")

    private var storage: LocalTaskStorage { LocalTaskStorage(paths: BethSupportPaths(directory: directory.path)) }

    @Test func nothingIsReadBeforeLoading() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try LocalTasksStore(storage: storage).add(LocalTaskDraft(title: "Water the plants", origin: .remoteConnector))

        let store = LocalTasksStore(storage: storage)

        #expect(store.tasks.isEmpty)
        store.load()
        #expect(store.tasks.map(\.title) == ["Water the plants"])
    }

    @Test func aChangeBeforeLoadingKeepsWhatWasSaved() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try LocalTasksStore(storage: storage).add(LocalTaskDraft(title: "First", origin: .remoteConnector))

        try LocalTasksStore(storage: storage).add(LocalTaskDraft(title: "Second", origin: .remoteConnector))

        #expect(LocalTasksStore(storage: storage).loaded().tasks.count == 2)
    }

    @Test func pausedSlackAndTasksGetNoClient() throws {
        let secrets = InMemorySecretStore()
        try secrets.saveToken("test-token", for: .slack)
        try secrets.saveToken("test-token", for: .linear)
        let slack = SlackClientFactory(secrets: secrets)
        slack.allows = { _ in false }
        let defaults = try #require(UserDefaults(suiteName: "beth-paused-\(UUID().uuidString)"))
        var tasks = TaskClientFactory(secrets: secrets, settings: AppSettings(userDefaults: defaults))
        tasks.isPollingAllowed = { false }

        #expect(slack.dependencies.makeClient() == nil)
        #expect(slack.focusDependencies.makeClient() == nil)
        #expect(tasks.dependencies.makeClient(.linear) == nil)
    }
}
