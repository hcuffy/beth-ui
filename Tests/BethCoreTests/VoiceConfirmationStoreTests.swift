import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class VoiceTestClock: Sendable {
    private let seconds = Mutex<TimeInterval>(0)

    func advance(_ interval: TimeInterval) {
        seconds.withLock { $0 += interval }
    }

    var now: Date { Date(timeIntervalSince1970: seconds.withLock { $0 }) }
}

@MainActor
struct VoiceConfirmationStoreTests {
    private let clock = VoiceTestClock()
    private let focusOn = VoiceConfirmation.Subject.action(.setFocus(true))

    private func pendingStore(_ subject: VoiceConfirmation.Subject) -> VoiceConfirmationStore {
        let store = VoiceConfirmationStore(now: { [clock] in clock.now })
        store.request(subject, effect: "Effect", utterance: 3)
        return store
    }

    @Test func aLaterUtteranceConfirms() {
        let store = pendingStore(focusOn)
        #expect(store.take(.voice(utterance: 4)) == focusOn)
        #expect(store.pending == nil)
    }

    @Test func theSameUtteranceDoesNotConfirm() {
        let store = pendingStore(focusOn)
        #expect(store.take(.voice(utterance: 3)) == nil)
        #expect(store.pending != nil)
    }

    @Test func expiredConfirmationsDoNothing() {
        let store = pendingStore(focusOn)
        clock.advance(15.1)
        #expect(store.take(.voice(utterance: 4)) == nil)
        #expect(store.take(.click) == nil)
        #expect(store.pending == nil)
    }

    @Test func returnWaitsSixHundredMilliseconds() {
        let store = pendingStore(focusOn)
        clock.advance(0.59)
        #expect(store.take(.returnKey) == nil)
        clock.advance(0.02)
        #expect(store.take(.returnKey) == focusOn)
    }

    @Test func agentRepliesNeverAcceptReturn() {
        let subject = VoiceConfirmation.Subject.agentReply(sessionId: "session")
        let store = pendingStore(subject)
        clock.advance(2)
        #expect(store.take(.returnKey) == nil)
        #expect(store.take(.voice(utterance: 4)) == subject)
    }

    @Test func returnGuardRestartsWhenThePanelBecomesKeyAgain() {
        let store = pendingStore(focusOn)
        clock.advance(5)
        store.markKeyFocus()
        clock.advance(0.59)
        #expect(store.take(.returnKey) == nil)
        clock.advance(0.02)
        #expect(store.take(.returnKey) == focusOn)
    }

    @Test func keyFocusIsClaimedOncePerConfirmation() {
        let store = pendingStore(focusOn)
        #expect(store.claimKeyFocus())
        #expect(!store.claimKeyFocus())
        store.request(focusOn, effect: "Effect", utterance: 5)
        #expect(store.claimKeyFocus())
    }

    @Test func cancelDiscards() {
        let store = pendingStore(focusOn)
        store.cancel()
        #expect(store.take(.click) == nil)
    }
}
