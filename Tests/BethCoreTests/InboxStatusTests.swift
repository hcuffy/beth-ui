import Testing

@testable import BethCore

struct InboxStatusTests {
    private func states(_ overrides: [TaskSource: TaskSourceState] = [:]) -> [TaskSource: TaskSourceState] {
        var all = Dictionary(uniqueKeysWithValues: TaskSource.allCases.map { ($0, TaskSourceState.notConfigured) })
        for (source, state) in overrides { all[source] = state }
        return all
    }

    @Test func nothingConfiguredIsNotAllClear() {
        #expect(InboxStatus.make(taskStates: states(), slackState: .notConfigured) == .nothingConnected)
    }

    @Test func loadedSourceMeansAllClear() {
        #expect(InboxStatus.make(taskStates: states([.github: .loaded(count: 0)]), slackState: .notConfigured) == .allClear)
        #expect(InboxStatus.make(taskStates: states(), slackState: .loaded) == .allClear)
    }

    @Test func failedSourcesAreCountedAcrossTasksAndSlack() {
        let failing = states([.github: .failed(message: "No"), .linear: .failed(message: "No"), .gitlab: .loaded(count: 1)])
        let status = InboxStatus.make(taskStates: failing, slackState: .failed(message: "No"))
        #expect(status == .sourcesFailed(count: 3))
        #expect(status.failureLine == "3 sources failed to load")
        #expect(status.failedCount == 3)
    }

    @Test func singleFailureReadsInTheSingular() {
        let status = InboxStatus.make(taskStates: states([.github: .failed(message: "No")]), slackState: .notConfigured)
        #expect(status.failureLine == "1 source failed to load")
    }

    @Test func failureWinsOverLoading() {
        let status = InboxStatus.make(taskStates: states([.github: .loading, .gitlab: .failed(message: "No")]), slackState: .loaded)
        #expect(status == .sourcesFailed(count: 1))
    }

    @Test func loadingWithoutFailureShowsLoading() {
        #expect(InboxStatus.make(taskStates: states([.github: .loading]), slackState: .notConfigured) == .loading)
        #expect(InboxStatus.allClear.failureLine == nil)
    }
}
