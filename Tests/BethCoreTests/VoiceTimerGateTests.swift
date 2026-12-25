import Foundation
import Testing

@testable import BethCore

@MainActor
struct VoiceTimerGateTests {
    private final class Clock: @unchecked Sendable {
        var date = InboxFixtures.base
    }

    private func state(_ timer: VoiceTimerState) -> VoiceLiveState {
        var state = VoiceLiveState()
        state.hasTMetric = true
        state.timer = timer
        return state
    }

    @Test(arguments: [VoiceAction.startTimer(note: "review"), .stopTimer])
    func timerActionsAlwaysAsk(action: VoiceAction) {
        #expect(action.risk == .confirm)
        let plan = VoiceActionPlanner.plan(for: action, state: state(.running(TMetricTimer(taskName: "Old"))))
        guard case .askConfirmation(let effect) = plan else {
            Issue.record("expected a confirmation")
            return
        }
        #expect(effect.contains("Old"))
    }

    @Test func refusalsFollowTheLiveState() {
        #expect(VoiceActionPlanner.refusal(for: .stopTimer, state: state(.stopped)) == "No timer is running.")
        #expect(VoiceActionPlanner.refusal(for: .stopTimer, state: state(.unknown)) != nil)
        #expect(VoiceActionPlanner.refusal(for: .startTimer(note: "  "), state: state(.stopped)) != nil)
        #expect(VoiceActionPlanner.refusal(for: .stopTimer, state: VoiceLiveState()) != nil)
    }

    @Test func aChangedTimerRefusesAtConfirmTime() {
        let asked = state(.running(TMetricTimer(taskName: "Old")))
        let changed = state(.running(TMetricTimer(taskName: "New")))
        #expect(VoiceActionPlanner.refusal(for: .stopTimer, askedIn: asked, current: asked) == nil)
        #expect(VoiceActionPlanner.refusal(for: .stopTimer, askedIn: asked, current: changed) != nil)
        #expect(VoiceActionPlanner.refusal(for: .startTimer(note: "x"), askedIn: asked, current: changed) != nil)
    }

    @Test func confirmationExpiresCancelsAndGuardsReturn() {
        let clock = Clock()
        let store = VoiceConfirmationStore(now: { clock.date })
        let subject = VoiceConfirmation.Subject.action(.stopTimer)
        store.request(subject, effect: "Stop", utterance: 1)
        #expect(store.take(.returnKey) == nil)
        #expect(store.take(.voice(utterance: 1)) == nil)
        clock.date += VoiceConfirmation.lifetime
        #expect(store.take(.click) == nil)
        store.request(subject, effect: "Stop", utterance: 2)
        store.cancel()
        #expect(store.take(.click) == nil)
        store.request(subject, effect: "Stop", utterance: 3)
        clock.date += VoiceConfirmation.returnKeyGuard
        #expect(store.take(.returnKey) == subject)
    }
}
