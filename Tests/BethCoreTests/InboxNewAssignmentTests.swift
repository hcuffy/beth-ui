import Foundation
import Testing

@testable import BethCore

@MainActor
struct InboxNewAssignmentTests {
    private typealias Fixtures = InboxFixtures

    private func issue(_ number: Int, source: TaskSource = .github) -> WorkItem {
        Fixtures.workItem(source: source, kind: .issue, number: number)
    }

    @Test func firstObservationIsTheBaseline() {
        let store = InboxStore(now: { Fixtures.base })
        let items = [issue(1), issue(2)]
        #expect(store.newIssueIds(in: items).isEmpty)
        store.observe(InboxIssueObservation(issues: items, loadedSources: [.github]))
        #expect(store.newIssueIds(in: items).isEmpty)
    }

    @Test func issuesAfterTheBaselineAreNewUntilDone() throws {
        let store = InboxStore(now: { Fixtures.base })
        store.observe(InboxIssueObservation(issues: [issue(1)], loadedSources: [.github]))
        let items = [issue(1), issue(2)]
        let newIds = store.newIssueIds(in: items)
        #expect(newIds == [issue(2).id])
        let entries = InboxBuilder.entries(InboxSources(agents: [], workItems: items, slackItems: [], newIssueIds: newIds))
        #expect(entries.map(\.reason) == [.newAssignment])
        let entry = try #require(entries.first)
        store.markDone(entry)
        #expect(store.newIssueIds(in: items).isEmpty)
    }

    @Test func eachSourceGetsItsOwnBaseline() {
        let store = InboxStore(now: { Fixtures.base })
        store.observe(InboxIssueObservation(issues: [issue(1)], loadedSources: [.github]))
        let gitlab = issue(5, source: .gitlab)
        #expect(store.newIssueIds(in: [gitlab]).isEmpty)
        store.observe(InboxIssueObservation(issues: [gitlab], loadedSources: [.github, .gitlab]))
        #expect(store.newIssueIds(in: [gitlab]).isEmpty)
    }

    @Test func linearIssuesAreNeverTracked() {
        let store = InboxStore(now: { Fixtures.base })
        store.observe(InboxIssueObservation(issues: [], loadedSources: [.linear]))
        let linear = issue(3, source: .linear)
        store.observe(InboxIssueObservation(issues: [linear], loadedSources: [.linear]))
        #expect(store.newIssueIds(in: [linear]).isEmpty)
        #expect(store.memory.baselinedSources.isEmpty)
    }

    @Test func memoryPersistsAcrossStores() {
        let directory = NSTemporaryDirectory() + "beth-inbox-memory-" + UUID().uuidString
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let storage = InboxTriageStorage(paths: BethSupportPaths(directory: directory))
        InboxStore(storage: storage, now: { Fixtures.base }).loaded().observe(InboxIssueObservation(issues: [issue(1)], loadedSources: [.github]))
        let reloaded = InboxStore(storage: storage, now: { Fixtures.base }).loaded()
        #expect(reloaded.newIssueIds(in: [issue(1), issue(2)]) == [issue(2).id])
    }

    @Test func filterMatchesTitleSourceAndGroupWithoutCaseOrAccents() {
        var item = Fixtures.workItem(kind: .reviewRequest, number: 7)
        item.title = "Café login"
        let entries = InboxBuilder.entries(
            InboxSources(agents: [Fixtures.agent(status: .waitingForReply)], workItems: [item], slackItems: [Fixtures.conversation()]))
        #expect(InboxFilter.filtered(entries, matching: "cafe LOGIN").count == 1)
        #expect(InboxFilter.filtered(entries, matching: "reviews github").count == 1)
        #expect(InboxFilter.filtered(entries, matching: "  ").count == entries.count)
        #expect(InboxFilter.filtered(entries, matching: "nothing-matches").isEmpty)
    }
}
