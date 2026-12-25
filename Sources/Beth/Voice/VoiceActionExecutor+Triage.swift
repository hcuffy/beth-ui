import BethCore
import Foundation

extension VoiceActionExecutor {
    var timerState: VoiceTimerState {
        let store = context.inbox.tmetric
        guard store.hasLoadedTimer else { return .unknown }
        return store.timer.map(VoiceTimerState.running) ?? .stopped
    }

    func afterReadingTimer(_ then: @escaping @MainActor () -> Void) {
        let utterance = VoiceCoordinator.shared.confirmations.utterance
        Task {
            if context.services.hasTMetric { await context.inbox.tmetric.refreshTimer() }
            guard utterance == VoiceCoordinator.shared.confirmations.utterance else { return }
            then()
        }
    }

    func triage(_ command: InboxCommand) {
        let inbox = context.inbox
        let list = inbox.filteredList
        if let reason = InboxCommandRunner.refusal(for: command, in: list) {
            VoiceCoordinator.shared.announce(reason)
            return
        }
        let previous = list.selected
        guard let outcome = inbox.run(command), let undo = outcome.undo else { return }
        let appModel = context.appModel
        VoiceCoordinator.shared.confirmations.rememberUndo {
            undo()
            appModel.selectedInboxId = previous?.id
        }
        VoiceCoordinator.shared.announce(command == .done ? "Done." : "Snoozed.")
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
            let started = await context.inbox.tmetric.startTimer(note: TimerNote.limited(note))
            VoiceCoordinator.shared.announce(started ? "Timer started." : "The timer did not start.")
        }
    }

    func stopTimer() {
        Task {
            let stopped = await context.inbox.tmetric.stopTimer()
            VoiceCoordinator.shared.announce(stopped ? "Timer stopped." : "The timer did not stop.")
        }
    }
}
