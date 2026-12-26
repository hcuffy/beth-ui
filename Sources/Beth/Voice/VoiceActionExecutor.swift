import BethCore
import Foundation

@MainActor
struct VoiceActionExecutor {
    let context: PaletteContext

    private var voice: VoiceCoordinator { VoiceCoordinator.shared }
    private var confirmations: VoiceConfirmationController { voice.confirmations }

    var liveState: VoiceLiveState {
        var state = VoiceLiveState()
        state.hasSlack = context.services.hasSlack
        state.isFocusEnabled = context.focus.store.isEnabled
        state.isVacationEnabled = context.focus.vacation.store.isEnabled
        state.canEnableVacation = context.focus.vacation.store.canEnable
        state.vacationReturnText = context.focus.vacation.store.returnDateText
        state.section = VoiceSection(rawValue: context.appModel.selection.rawValue)
        state.hasTMetric = context.services.hasTMetric
        state.timer = context.inbox.tmetric.voiceTimerState
        return state
    }

    func run(_ action: VoiceAction, then done: @escaping @MainActor () -> Void = {}) {
        if VoiceActionPlanner.isTimer(action) {
            afterReadingTimer {
                plan(action)
            } finally: {
                done()
            }
        } else {
            plan(action)
            done()
        }
    }

    private func plan(_ action: VoiceAction) {
        let asked = liveState
        switch VoiceActionPlanner.plan(for: action, state: asked) {
        case .perform: perform(action)
        case .askConfirmation(let effect):
            let handlers = VoiceConfirmationHandlers(perform: { confirmed(action, askedIn: asked) })
            confirmations.ask(.action(action), effect: effect, handlers: handlers)
        case .showScreen(let task):
            show(section: task.section, tab: task.settingsTab)
            voice.announce("Beth does not do this by voice. Use the screen.")
        case .refuse(let reason): voice.announce(reason)
        }
    }

    func run(_ item: PaletteItem) {
        if item.id == PaletteVoicePolicy.toggleFocusId {
            run(.setFocus(!context.focus.store.isEnabled))
            return
        }
        switch PaletteVoicePolicy.risk(forItemId: item.id) {
        case .immediate, .undoable: performItem(item)
        case .confirm where item.id == "action:close-tab": askToCloseTab(item)
        case .confirm:
            let handlers = VoiceConfirmationHandlers(perform: { performItem(item) })
            confirmations.ask(
                .paletteItem(id: item.id, title: item.title), effect: PaletteVoicePolicy.effect(forItemTitle: item.title), handlers: handlers)
        case .screenOnly: voice.announce("Beth does not run \"\(item.title)\" by voice.")
        case nil: voice.announce("Beth cannot run that by voice.")
        }
    }

    private func askToCloseTab(_ item: PaletteItem) {
        let store = context.opener.terminalStore
        guard let target = VoiceTabClose(store: store) else {
            voice.announce("No terminal tab is open.")
            return
        }
        let handlers = VoiceConfirmationHandlers(perform: {
            if let reason = target.close(in: store) { voice.announce(reason) }
        })
        confirmations.ask(.paletteItem(id: item.id, title: item.title), effect: target.effect, handlers: handlers)
    }

    private func confirmed(_ action: VoiceAction, askedIn asked: VoiceLiveState) {
        guard VoiceActionPlanner.isTimer(action) else {
            performIfStillAllowed(action, askedIn: asked)
            return
        }
        Task {
            guard await readTimer() else { return }
            performIfStillAllowed(action, askedIn: asked)
        }
    }

    private func performIfStillAllowed(_ action: VoiceAction, askedIn asked: VoiceLiveState) {
        if let reason = VoiceActionPlanner.refusal(for: action, askedIn: asked, current: liveState) {
            voice.announce(reason)
        } else {
            perform(action)
        }
    }

    private func perform(_ action: VoiceAction) {
        switch action {
        case .navigate(let section): show(section: section, tab: nil)
        case .openSettings(let tab): show(section: .settings, tab: tab)
        case .setTerminal(let isVisible): setTerminal(isVisible)
        case .setFocus(let isOn): context.focus.store.setEnabled(isOn)
        case .setVacation(let isOn): context.focus.vacation.store.setEnabled(isOn)
        case .confirm: voice.announce("Nothing to confirm.")
        case .cancel: dismissPending()
        case .stopListening:
            dismissPending()
            VoiceControlCoordinator.shared.mode.stop()
        case .showBeth: VoiceControlCoordinator.shared.showBeth()
        case .undo: if !confirmations.undo() { voice.announce("Nothing to undo.") }
        case .inbox(let command): triage(command)
        case .setFilter(let text): setFilter(text)
        case .clearFilter: clearFilter()
        case .addTask(let title): addTask(title)
        case .startTimer(let note): startTimer(note)
        case .stopTimer: stopTimer()
        case .scroll(let scroll): self.scroll(scroll)
        case .selectRow(let number): selectRow(number)
        case .typeText(let text): type(text)
        case .showHelp: context.appModel.isVoiceHelpVisible = true
        case .screenTask: break
        }
    }

    private func dismissPending() {
        context.appModel.pendingAgentReply = nil
        context.appModel.isVoiceHelpVisible = false
        confirmations.cancel()
    }

    private func show(section: VoiceSection, tab: VoiceSettingsTab?) {
        guard let target = SidebarSection(rawValue: section.rawValue), target.isVisible(with: context.services) else {
            voice.announce("That section is not set up yet.")
            return
        }
        if let tab, let settingsTab = SettingsTab(rawValue: tab.rawValue) { context.appModel.settingsTab = settingsTab }
        if target == .settings { context.openSettings() } else { context.appModel.selection = target }
    }

    private func setTerminal(_ isVisible: Bool) {
        let store = context.opener.terminalStore
        guard store.isDrawerVisible != isVisible else { return }
        let restore = store.drawerRestorer()
        store.toggleDrawer()
        confirmations.rememberUndo(restore)
    }

    private func performItem(_ item: PaletteItem) {
        guard let entry = PaletteEntryBuilder(context: context).entries().first(where: { $0.item.id == item.id }) else {
            voice.announce("\"\(item.title)\" is no longer available.")
            return
        }
        rememberUndo(forItemId: item.id)
        entry.run()
        voice.announce(item.title)
    }

    private func rememberUndo(forItemId id: String) {
        guard PaletteVoicePolicy.risk(forItemId: id) == .undoable else { return }
        if id == "action:toggle-terminal" {
            confirmations.rememberUndo(context.opener.terminalStore.drawerRestorer())
        } else {
            let settings = context.settings
            let previous = settings.mutedUntil
            confirmations.rememberUndo { settings.mutedUntil = previous }
        }
    }
}
