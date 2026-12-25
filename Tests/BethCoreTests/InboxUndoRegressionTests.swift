import Foundation
import Testing

@testable import BethCore

@MainActor
struct InboxUndoRegressionTests {
    private func issue(_ number: Int) -> WorkItem {
        InboxFixtures.workItem(source: .github, kind: .issue, number: number)
    }

    @Test func undoingASnoozeKeepsAnOlderDoneNewAssignment() {
        let probe = InboxCommandProbe()
        probe.inbox.observe(InboxIssueObservation(issues: [], loadedSources: [.github]))
        let item = issue(2)
        let assigned = InboxEntry(
            id: "task:\(item.id)", reason: .newAssignment, date: InboxFixtures.base, revision: "assigned", content: .workItem(item))
        _ = probe.runner.run(.done, in: InboxList(entries: [assigned], selectedId: assigned.id))
        let known = probe.inbox.memory.knownIssues
        var comment = assigned
        comment.reason = .newComment
        comment.revision = "comment:1"
        let outcome = probe.runner.run(.snoozeOneHour, in: InboxList(entries: [comment], selectedId: comment.id))
        #expect(probe.inbox.visible([comment]).isEmpty)
        #expect(outcome?.undo?() == nil)
        #expect(probe.inbox.visible([comment]).map(\.reason) == [.newComment])
        #expect(probe.inbox.memory.knownIssues == known)
        #expect(probe.inbox.newIssueIds(in: [item]).isEmpty)
    }

    @Test func undoPutsBackTheEarlierRecord() {
        let probe = InboxCommandProbe()
        let entry = InboxFixtures.entry(id: "a", revision: "r1")
        probe.inbox.markDone(entry)
        let change = probe.inbox.snooze(InboxFixtures.entry(id: "a", revision: "r2"), until: InboxFixtures.base.addingTimeInterval(60))
        change.map(probe.inbox.revert)
        #expect(probe.inbox.visible([entry]).isEmpty)
    }

    @Test func aFailedRestoreIsReported() throws {
        let probe = InboxCommandProbe()
        _ = try probe.localTasks.add(LocalTaskDraft(title: "Buy milk", origin: .voice))
        let entries = InboxBuilder.entries(InboxSources(agents: [], workItems: [], slackItems: [], localTasks: probe.localTasks.tasks))
        let outcome = probe.runner.run(.done, in: InboxList(entries: entries, selectedId: entries.first?.id))
        for number in 0..<LocalTaskValidator.maximumTasks {
            _ = try probe.localTasks.add(LocalTaskDraft(title: "Task \(number)", origin: .voice))
        }
        #expect(outcome?.undo?() == "Beth could not restore the task \"Buy milk\".")
    }

    @Test func aTaskThatCannotBeSavedAsDoneKeepsTheSelection() throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let paths = BethSupportPaths(directory: directory)
        let localTasks = LocalTasksStore(storage: LocalTaskStorage(paths: paths))
        _ = try localTasks.add(LocalTaskDraft(title: "Buy milk", origin: .voice))
        try FileManager.default.removeItem(atPath: directory)
        try Data().write(to: URL(fileURLWithPath: directory))
        let runner = InboxCommandRunner(
            InboxCommandRunner.Dependencies(
                inbox: InboxStore(), localTasks: localTasks, open: { _ in }, dismissFocus: { _ in }))
        let entries = InboxBuilder.entries(InboxSources(agents: [], workItems: [], slackItems: [], localTasks: localTasks.tasks))
        let outcome = runner.run(.done, in: InboxList(entries: entries, selectedId: entries.first?.id))
        #expect(outcome?.failure != nil)
        #expect(outcome?.undo == nil)
        #expect(outcome?.selectedId == entries.first?.id)
        #expect(localTasks.tasks.count == 1)
    }
}
