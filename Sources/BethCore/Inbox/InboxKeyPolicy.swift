import Foundation

public enum InboxKeyPolicy {
    public enum TimerAction: Equatable, Sendable {
        case ignore
        case confirmStop
        case confirmStart
    }

    public static func allows(key: String, for reason: InboxReason) -> Bool {
        reason != .focusPending || key == "e"
    }

    public static func timerAction(hasTimerAccount: Bool, isTimerRunning: Bool) -> TimerAction {
        guard hasTimerAccount else { return .ignore }
        return isTimerRunning ? .confirmStop : .confirmStart
    }
}
