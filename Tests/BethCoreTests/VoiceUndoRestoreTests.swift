import Foundation
import Testing

@testable import BethCore

@MainActor
struct VoiceUndoRestoreTests {
    private func issue(_ number: Int) -> WorkItem {
        InboxFixtures.workItem(source: .github, kind: .issue, number: number)
    }

    @Test func doneOnANewAssignmentIsUndone() throws {
        let probe = InboxCommandProbe()
        probe.inbox.observe(InboxIssueObservation(issues: [issue(1)], loadedSources: [.github]))
        let items = [issue(1), issue(2)]
        let entries = InboxBuilder.entries(
            InboxSources(agents: [], workItems: items, slackItems: [], newIssueIds: probe.inbox.newIssueIds(in: items)))
        let entry = try #require(entries.first)
        let outcome = probe.runner.run(.done, in: InboxList(entries: entries, selectedId: entry.id))
        #expect(probe.inbox.newIssueIds(in: items).isEmpty)
        _ = outcome?.undo?()
        #expect(probe.inbox.newIssueIds(in: items) == [issue(2).id])
    }

    @Test func doneOnALocalTaskIsUndone() throws {
        let probe = InboxCommandProbe()
        let task = try probe.localTasks.add(LocalTaskDraft(title: "Buy milk", origin: .voice))
        let entries = InboxBuilder.entries(InboxSources(agents: [], workItems: [], slackItems: [], localTasks: probe.localTasks.tasks))
        let outcome = probe.runner.run(.done, in: InboxList(entries: entries, selectedId: entries.first?.id))
        #expect(probe.localTasks.tasks.isEmpty)
        _ = outcome?.undo?()
        #expect(probe.localTasks.tasks == [task])
    }

    @Test func addedTaskCanBeRemovedAndRestoreNeverDuplicates() throws {
        let store = LocalTasksStore()
        let task = try store.add(LocalTaskDraft(title: "Buy milk", origin: .voice))
        #expect(store.complete(id: task.id) == task)
        #expect(store.complete(id: task.id) == nil)
        #expect(store.restore(task))
        #expect(!store.restore(task))
        #expect(store.tasks == [task])
    }

    @Test func voiceOriginSurvivesSaving() throws {
        let data = try JSONEncoder().encode(LocalTaskOrigin.voice)
        #expect(try JSONDecoder().decode(LocalTaskOrigin.self, from: data) == .voice)
        #expect(LocalTaskOrigin.voice.title == "Voice")
    }

    @Test func filtersAreSetAndClearedPerSection() {
        var filters = ViewFilters()
        for section in [VoiceSection.inbox, .tasks, .mcp, .plugins] { filters.set("x", for: section) }
        filters.clear(.tasks)
        #expect([filters.inbox, filters.tasks, filters.mcp, filters.plugins] == ["x", "", "x", "x"])
        #expect(!ViewFilters.isFilterable(.agents))
        #expect(!ViewFilters.isFilterable(nil))
    }
}
