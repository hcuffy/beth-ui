import Foundation
import Testing

@testable import BethCore

@MainActor
final class InboxCommandProbe {
    let inbox = InboxStore(now: { InboxFixtures.base })
    let localTasks = LocalTasksStore()
    var opened: [String] = []
    var dismissed: [String] = []

    var runner: InboxCommandRunner {
        var dependencies = InboxCommandRunner.Dependencies(
            inbox: inbox, localTasks: localTasks, open: { self.opened.append($0.id) }, dismissFocus: { self.dismissed.append($0.id) })
        dependencies.now = { InboxFixtures.base }
        return InboxCommandRunner(dependencies)
    }

    static func entries() -> [InboxEntry] {
        ["a", "b", "c"].map { InboxFixtures.entry(id: $0) }
    }

    static func focusEntry() -> InboxEntry {
        let pending = FocusPendingEntry(
            channelId: "c", incomingMessageTs: "1", senderUserId: "U1", senderDisplayName: "Ann", autoReplyTs: "2",
            createdAt: InboxFixtures.base)
        return InboxEntry(id: pending.id, reason: .focusPending, date: InboxFixtures.base, revision: "1", content: .focusPending(pending))
    }
}

@MainActor
struct InboxCommandParityTests {
    private let probe = InboxCommandProbe()
    private let entries = InboxCommandProbe.entries()

    private func list(_ selectedId: String?, _ entries: [InboxEntry]? = nil) -> InboxList {
        InboxList(entries: entries ?? self.entries, selectedId: selectedId)
    }

    @Test(arguments: [("j", InboxCommand.next), ("k", .previous), ("e", .done), ("h", .snoozeOneHour)])
    func keysMapToTheSameCommandsAsVoice(key: String, command: InboxCommand) {
        #expect(InboxCommand(key: key) == command)
        let phrase = ["j": "next", "k": "previous", "e": "done", "h": "snooze"][key] ?? ""
        #expect(VoiceGrammar.parse(phrase, items: []) == .action(.inbox(command)))
    }

    @Test func movingFollowsSectionOrderAndStopsAtTheEnds() {
        let ordered = InboxSummary.sections(entries).flatMap(\.entries).map(\.id)
        #expect(probe.runner.run(.next, in: list(nil))?.selectedId == ordered.first)
        #expect(probe.runner.run(.previous, in: list(nil))?.selectedId == ordered.last)
        #expect(probe.runner.run(.next, in: list(ordered.first))?.selectedId == ordered[1])
        #expect(probe.runner.run(.next, in: list(ordered.last))?.selectedId == ordered.last)
        #expect(probe.runner.run(.first, in: list(ordered.last))?.selectedId == ordered.first)
    }

    @Test func doneSelectsTheNeighbourAndCanBeUndone() {
        let ordered = InboxSummary.sections(entries).flatMap(\.entries)
        let outcome = probe.runner.run(.done, in: list(ordered[1].id))
        #expect(outcome?.selectedId == ordered[2].id)
        #expect(probe.inbox.visible(entries).count == 2)
        _ = outcome?.undo?()
        #expect(probe.inbox.visible(entries).count == 3)
    }

    @Test(arguments: [InboxCommand.snoozeOneHour, .snoozeTomorrow])
    func snoozeHidesAndUndoRestores(command: InboxCommand) {
        let outcome = probe.runner.run(command, in: list("a"))
        #expect(probe.inbox.visible(entries).map(\.id) == ["b", "c"])
        _ = outcome?.undo?()
        #expect(probe.inbox.visible(entries).count == 3)
    }

    @Test func openActsOnTheSelectionOnly() {
        #expect(probe.runner.run(.open, in: list(nil)) == nil)
        _ = probe.runner.run(.open, in: list("b"))
        #expect(probe.opened == ["b"])
    }

    @Test func nothingSelectedChangesNothing() {
        #expect(probe.runner.run(.done, in: list(nil)) == nil)
        #expect(InboxCommandRunner.refusal(for: .done, in: list(nil)) == "Select an Inbox item first.")
        #expect(InboxCommandRunner.refusal(for: .next, in: list(nil, [])) == "The Inbox is empty.")
    }

    @Test func focusRepliesAreDismissedByKeyButRefusedByVoice() {
        let focus = InboxCommandProbe.focusEntry()
        let focusList = list("focus:c", [focus])
        #expect(probe.runner.run(.snoozeOneHour, in: focusList) == nil)
        #expect(InboxCommandRunner.refusal(for: .done, in: focusList) != nil)
        let outcome = probe.runner.run(.done, in: focusList)
        #expect(outcome?.undo == nil)
        #expect(probe.dismissed == ["focus:c"])
    }
}
