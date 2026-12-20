import Testing

@testable import BethCore

struct InboxKeyPolicyTests {
    @Test func focusPendingRowsOnlyAllowDismiss() {
        #expect(InboxKeyPolicy.allows(key: "e", for: .focusPending))
        for key in ["t", "s", "h"] {
            #expect(!InboxKeyPolicy.allows(key: key, for: .focusPending))
        }
    }

    @Test func otherRowsAllowEveryKey() {
        for reason in InboxReason.allCases where reason != .focusPending {
            for key in ["e", "h", "s", "t"] {
                #expect(InboxKeyPolicy.allows(key: key, for: reason))
            }
        }
    }

    @Test func aRunningTimerAsksBeforeStopping() {
        #expect(InboxKeyPolicy.timerAction(hasTimerAccount: true, isTimerRunning: true) == .confirmStop)
        #expect(InboxKeyPolicy.timerAction(hasTimerAccount: true, isTimerRunning: false) == .confirmStart)
        #expect(InboxKeyPolicy.timerAction(hasTimerAccount: false, isTimerRunning: true) == .ignore)
    }
}
