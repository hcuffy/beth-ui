import Foundation
import Testing

@testable import BethCore

@MainActor
struct InboxTriageUndoTests {
    private let probe = InboxCommandProbe()
    private let lastAction = LastActionUndo()

    private var runner: InboxCommandRunner {
        var dependencies = InboxCommandRunner.Dependencies(
            inbox: probe.inbox, localTasks: probe.localTasks, open: { _ in }, dismissFocus: { _ in })
        dependencies.now = { InboxFixtures.base }
        dependencies.lastAction = lastAction
        return InboxCommandRunner(dependencies)
    }

    private func assignment(source: TaskSource) -> InboxSources {
        var item = InboxFixtures.workItem(source: source, kind: .issue, number: 4)
        item.attention = WorkItemAttention(reasons: [.newlyAssigned], latestDate: InboxFixtures.base, notificationIds: ["n1"])
        return InboxSources(agents: [], workItems: [item], slackItems: [], unreadAttentionIds: [item.id])
    }

    private func run(_ command: InboxCommand, on entries: [InboxEntry]) {
        _ = runner.run(command, in: InboxList(entries: entries, selectedId: entries.first?.id))
    }

    @Test(arguments: [TaskSource.linear, .github])
    func doneHidesANotificationAssignmentAndUndoRestoresIt(source: TaskSource) throws {
        let entries = InboxBuilder.entries(assignment(source: source))
        #expect(entries.map(\.revision) == ["assigned:n1"])
        let before = probe.inbox.memory
        run(.done, on: entries)
        #expect(probe.inbox.visible(entries).isEmpty)
        #expect(lastAction.undo()?.problem == nil)
        #expect(probe.inbox.visible(entries) == entries)
        #expect(probe.inbox.memory == before)
    }

    @Test func doneHidesANewIssueThatAlsoHasAnUnreadAssignment() {
        var sources = assignment(source: .github)
        sources.newIssueIds = Set(sources.workItems.map(\.id))
        run(.done, on: InboxBuilder.entries(sources))
        sources.newIssueIds = []
        #expect(probe.inbox.visible(InboxBuilder.entries(sources)).isEmpty)
    }

    @Test func undoRestoresACompletedLocalTaskOnlyOnce() throws {
        _ = try probe.localTasks.add(LocalTaskDraft(title: "Buy milk", origin: .voice))
        let entries = InboxBuilder.entries(InboxSources(agents: [], workItems: [], slackItems: [], localTasks: probe.localTasks.tasks))
        run(.done, on: entries)
        #expect(probe.localTasks.tasks.isEmpty)
        #expect(lastAction.barTitle == "Done")
        #expect(lastAction.undoTriage()?.selectedId == entries.first?.id)
        #expect(probe.localTasks.tasks.map(\.title) == ["Buy milk"])
        #expect(lastAction.undo() == nil)
        #expect(lastAction.barTitle == nil)
    }

    @Test func onlyTheLastActionIsUndone() {
        let entries = InboxCommandProbe.entries()
        run(.done, on: [entries[0]])
        run(.snoozeOneHour, on: [entries[1]])
        #expect(lastAction.barTitle == "Snoozed")
        _ = lastAction.undo()
        #expect(lastAction.undo() == nil)
        #expect(probe.inbox.visible(entries).map(\.id) == ["b", "c"])
    }

    @Test func dismissingTheBarKeepsTheUndo() {
        run(.done, on: [InboxFixtures.entry(id: "a")])
        lastAction.dismissBar()
        #expect(lastAction.barTitle == nil)
        #expect(lastAction.canUndoTriage)
    }

    @Test func anOtherActionReplacesTriageAndIsNotUndoneByTheTriageShortcut() {
        run(.done, on: [InboxFixtures.entry(id: "a")])
        lastAction.remember(UndoableAction(revert: { nil }))
        #expect(lastAction.barTitle == nil)
        #expect(lastAction.undoTriage() == nil)
        #expect(lastAction.canUndo)
    }

    @Test func dismissingAFocusReplyForgetsTheOlderUndo() {
        run(.done, on: [InboxFixtures.entry(id: "a")])
        run(.done, on: [InboxCommandProbe.focusEntry()])
        #expect(!lastAction.canUndo)
    }

    @Test func aFailedUndoStaysAvailableWithItsProblem() {
        lastAction.remember(UndoableAction(label: "Done", revert: { "Failed." }))
        #expect(lastAction.undo()?.problem == "Failed.")
        #expect(lastAction.problem == "Failed.")
        #expect(lastAction.canUndoTriage)
    }

    @Test func aFailedUndoShowsADismissedBarAgain() {
        lastAction.remember(UndoableAction(label: "Done", revert: { "Failed." }))
        lastAction.dismissBar()
        _ = lastAction.undoTriage()
        #expect(lastAction.barTitle == "Done")
    }

    @Test(arguments: [(UndoShortcutFocus.textField, UndoShortcutTarget.textUndo), (.terminal, .nothing), (.other, .triage)])
    func theUndoShortcutLeavesTextAndTerminalAlone(focus: UndoShortcutFocus, target: UndoShortcutTarget) {
        #expect(UndoShortcutPolicy.target(for: focus) == target)
    }
}
