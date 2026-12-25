import Testing

@testable import BethCore

struct VoiceActionPlannerTests {
    private func state(hasSlack: Bool = true, isFocusEnabled: Bool = false, isVacationEnabled: Bool = false) -> VoiceLiveState {
        var state = VoiceLiveState()
        state.hasSlack = hasSlack
        state.isFocusEnabled = isFocusEnabled
        state.isVacationEnabled = isVacationEnabled
        return state
    }

    private func needsConfirmation(_ action: VoiceAction, _ state: VoiceLiveState) -> Bool {
        if case .askConfirmation = VoiceActionPlanner.plan(for: action, state: state) { true } else { false }
    }

    @Test func focusAndVacationAlwaysAskInBothDirections() {
        #expect(needsConfirmation(.setFocus(true), state()))
        #expect(needsConfirmation(.setFocus(false), state(isFocusEnabled: true)))
        #expect(needsConfirmation(.setVacation(true), state()))
        #expect(needsConfirmation(.setVacation(false), state(isVacationEnabled: true)))
    }

    @Test func effectIsSpelledOut() {
        #expect(
            VoiceActionPlanner.plan(for: .setFocus(true), state: state())
                == .askConfirmation(effect: "Turn on Focus auto-reply. Beth will answer Slack messages for you."))
    }

    @Test func liveStateIsChecked() {
        #expect(VoiceActionPlanner.refusal(for: .setFocus(true), state: state(isFocusEnabled: true)) != nil)
        #expect(VoiceActionPlanner.refusal(for: .setFocus(true), state: state(hasSlack: false)) != nil)
        #expect(VoiceActionPlanner.refusal(for: .setVacation(false), state: state()) != nil)
        var expired = state()
        expired.canEnableVacation = false
        #expect(VoiceActionPlanner.refusal(for: .setVacation(true), state: expired) != nil)
        #expect(VoiceActionPlanner.refusal(for: .setFocus(false), state: state(hasSlack: false, isFocusEnabled: true)) == nil)
    }

    @Test(arguments: VoiceScreenTask.allCases)
    func screenOnlyActionsNeverExecute(task: VoiceScreenTask) {
        #expect(VoiceAction.screenTask(task).risk == .screenOnly)
        #expect(VoiceActionPlanner.plan(for: .screenTask(task), state: state()) == .showScreen(task))
    }

    @Test func aConfirmTierActionIsNeverPerformed() {
        let actions: [VoiceAction] = [.setFocus(true), .setFocus(false), .setVacation(true), .setVacation(false)]
        for action in actions {
            #expect(action.risk == .confirm)
            let current = state(isFocusEnabled: action == .setFocus(false), isVacationEnabled: action == .setVacation(false))
            #expect(needsConfirmation(action, current))
        }
    }

    @Test func aChangedReturnDateStopsTheConfirm() {
        var asked = state()
        asked.vacationReturnText = "Monday"
        var current = asked
        #expect(VoiceActionPlanner.refusal(for: .setVacation(true), askedIn: asked, current: current) == nil)
        current.vacationReturnText = "Friday"
        #expect(VoiceActionPlanner.refusal(for: .setVacation(true), askedIn: asked, current: current) != nil)
    }

    @Test func riskTiers() {
        #expect(VoiceAction.navigate(.inbox).risk == .immediate)
        #expect(VoiceAction.setTerminal(isVisible: true).risk == .undoable)
        #expect(VoiceAction.setVacation(false).risk == .confirm)
        #expect(PaletteVoicePolicy.risk(forItemId: "action:toggle-focus") == .confirm)
    }
}
