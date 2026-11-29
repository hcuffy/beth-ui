import Foundation
import Testing

@testable import BethCore

private struct FakeCodeHost: CodeHost {
    let source = TaskSource.github
    let host = "github.com"
    let failure: TaskClientError?
    let labels: LabelRecorder

    func currentAccount() async throws(TaskClientError) -> TaskAccount { TaskAccount(login: "test-user", displayName: "Test User") }
    func assignedItems() async throws(TaskClientError) -> [WorkItem] { [] }

    func addLabel(_ label: String, to item: WorkItem) async throws(TaskClientError) {
        if let failure { throw failure }
        labels.add(label)
    }
}

private final class LabelRecorder: @unchecked Sendable {
    private(set) var values: [String] = []

    func add(_ value: String) { values.append(value) }
}

@MainActor
struct StartTaskSettingsTests {
    private func defaults() throws -> (UserDefaults, String) {
        let suite = "io.github.hcuffy.beth.tests.start-\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suite)), suite)
    }

    @Test func defaultsAndPersistence() throws {
        let (store, suite) = try defaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let settings = AppSettings(userDefaults: store)
        #expect(settings.linearTeamRepositories.isEmpty)
        #expect(!settings.startTaskUsesWorktree)
        #expect(settings.startTaskLabel.isEmpty)
        settings.linearTeamRepositories = ["ABC": "/Users/example/app"]
        settings.startTaskUsesWorktree = true
        settings.startTaskLabel = "in-progress"
        let reloaded = AppSettings(userDefaults: store)
        #expect(reloaded.linearTeamRepositories == ["ABC": "/Users/example/app"])
        #expect(reloaded.startTaskUsesWorktree)
        #expect(reloaded.startTaskLabel == "in-progress")
        let snapshot = reloaded.startTaskSettings
        #expect(snapshot.advisorModelId == "claude-opus-5-5")
        #expect(snapshot.remoteConfiguration.githubBaseUrl == AppSettings.defaultGithubBaseUrl)
    }

    private func plan(label: String) -> StartTaskPlan {
        var item = WorkItem(
            source: .github, kind: .issue, identifier: "#3", title: "Fix", url: URL(string: "https://example.com/3") ?? URL(fileURLWithPath: "/"))
        item.projectPath = "example/app"
        let context = StartTaskContext(repositories: [], origins: [:], settings: StartTaskSettings(label: label))
        return StartTaskPlanner.plan(for: item, repository: nil, context: context)
    }

    @Test func markerAddsTheConfiguredLabelThroughACodeHost() async {
        let recorder = LabelRecorder()
        let outcome = await StartTaskMarker.markStarted(plan(label: "in-progress"), client: FakeCodeHost(failure: nil, labels: recorder))
        #expect(outcome == .succeeded)
        #expect(recorder.values == ["in-progress"])
    }

    @Test func markerReportsFailuresAndMissingClients() async {
        let failing = FakeCodeHost(failure: .forbidden, labels: LabelRecorder())
        #expect(await StartTaskMarker.markStarted(plan(label: "x"), client: failing) == .failed(TaskClientError.forbidden.message))
        #expect(await StartTaskMarker.markStarted(plan(label: "x"), client: nil) == .failed("No token saved for GitHub."))
        #expect(await StartTaskMarker.markStarted(plan(label: ""), client: FakeCodeHost(failure: nil, labels: LabelRecorder())) == .skipped)
    }
}
