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
        return state
    }

    func run(_ action: VoiceAction) {
        switch VoiceActionPlanner.plan(for: action, state: liveState) {
        case .perform: perform(action)
        case .askConfirmation(let effect):
            confirmations.ask(.action(action), effect: effect) { performIfStillAllowed(action) }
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
        case .confirm:
            confirmations.ask(.paletteItem(id: item.id, title: item.title), effect: PaletteVoicePolicy.effect(forItemTitle: item.title)) {
                performItem(item)
            }
        case .screenOnly: voice.announce("Beth does not run \"\(item.title)\" by voice.")
        case nil: voice.announce("Beth cannot run that by voice.")
        }
    }

    private func performIfStillAllowed(_ action: VoiceAction) {
        if let reason = VoiceActionPlanner.refusal(for: action, state: liveState) {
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
        case .cancel, .stopListening: confirmations.cancel()
        case .undo: if !confirmations.undo() { voice.announce("Nothing to undo.") }
        case .screenTask: break
        }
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
        store.toggleDrawer()
        confirmations.rememberUndo { store.toggleDrawer() }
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
            let store = context.opener.terminalStore
            confirmations.rememberUndo { store.toggleDrawer() }
        } else {
            let settings = context.settings
            let previous = settings.mutedUntil
            confirmations.rememberUndo { settings.mutedUntil = previous }
        }
    }
}
