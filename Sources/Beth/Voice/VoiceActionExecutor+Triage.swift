import BethCore
import Foundation

extension VoiceActionExecutor {
    func afterReadingTimer(_ then: @escaping @MainActor () -> Void, finally done: @escaping @MainActor () -> Void) {
        let utterance = VoiceCoordinator.shared.confirmations.utterance
        Task {
            let isFresh = await readTimer()
            if isFresh, utterance == VoiceCoordinator.shared.confirmations.utterance { then() }
            done()
        }
    }

    func readTimer() async -> Bool {
        guard context.services.hasTMetric else { return true }
        if await context.inbox.tmetric.readTimerFresh() { return true }
        VoiceCoordinator.shared.announce("Beth could not read the timer.")
        return false
    }

    func triage(_ command: InboxCommand) {
        let inbox = context.inbox
        let list = inbox.filteredList
        if let reason = InboxCommandRunner.refusal(for: command, in: list) {
            VoiceCoordinator.shared.announce(reason)
            return
        }
        let previous = list.selected
        guard let outcome = inbox.run(command) else { return }
        if let failure = outcome.failure {
            VoiceCoordinator.shared.announce(failure)
            return
        }
        guard let undo = outcome.undo else { return }
        rememberTriageUndo(undo, selecting: previous?.id)
        VoiceCoordinator.shared.announce(command == .done ? "Done." : "Snoozed.")
    }

    private func rememberTriageUndo(_ undo: @escaping InboxUndo, selecting id: String?) {
        let appModel = context.appModel
        VoiceCoordinator.shared.confirmations.rememberUndo {
            if let problem = undo() {
                VoiceCoordinator.shared.announce(problem)
                rememberTriageUndo(undo, selecting: id)
            } else {
                appModel.selectedInboxId = id
            }
        }
    }

    func setFilter(_ text: String) {
        guard let section = liveState.section else { return }
        context.appModel.filters.set(text, for: section)
    }

    func clearFilter() {
        guard let section = liveState.section else { return }
        context.appModel.filters.clear(section)
        if section == .tasks { context.appModel.taskFilter = TaskFilter() }
    }

    func addTask(_ title: String) {
        let localTasks = context.inbox.localTasks
        do {
            let task = try localTasks.add(LocalTaskDraft(title: title, origin: .voice))
            VoiceCoordinator.shared.confirmations.rememberUndo { localTasks.complete(id: task.id) }
            VoiceCoordinator.shared.announce("Added \"\(PaletteEntryBuilder.clean(task.title))\".")
        } catch {
            VoiceCoordinator.shared.announce(error.message)
        }
    }

    func startTimer(_ note: String) {
        Task {
            let result = await context.inbox.tmetric.switchTimer(note: TimerNote.limited(note))
            VoiceCoordinator.shared.announce(result.notice)
        }
    }

    func stopTimer() {
        Task {
            let stopped = await context.inbox.tmetric.stopTimer()
            VoiceCoordinator.shared.announce(stopped ? "Timer stopped." : "The timer did not stop.")
        }
    }
}
