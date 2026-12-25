import Foundation

public struct VoiceLiveState: Equatable, Sendable {
    public var hasSlack = false
    public var isFocusEnabled = false
    public var isVacationEnabled = false
    public var canEnableVacation = true
    public var vacationReturnText: String?

    public init() {}
}

public enum VoiceActionPlan: Equatable, Sendable {
    case perform
    case askConfirmation(effect: String)
    case showScreen(VoiceScreenTask)
    case refuse(String)
}

public enum VoiceActionPlanner {
    public static func plan(for action: VoiceAction, state: VoiceLiveState) -> VoiceActionPlan {
        if let refusal = refusal(for: action, state: state) { return .refuse(refusal) }
        switch action.risk {
        case .screenOnly:
            guard case .screenTask(let task) = action else { return .refuse("Beth does not do this by voice.") }
            return .showScreen(task)
        case .confirm: return .askConfirmation(effect: effect(of: action, state: state))
        case .immediate, .undoable: return .perform
        }
    }

    public static func refusal(for action: VoiceAction, askedIn asked: VoiceLiveState, current: VoiceLiveState) -> String? {
        if let refusal = refusal(for: action, state: current) { return refusal }
        guard action == .setVacation(true), asked.vacationReturnText != current.vacationReturnText else { return nil }
        return "The return date changed. Say the command again."
    }

    public static func refusal(for action: VoiceAction, state: VoiceLiveState) -> String? {
        switch action {
        case .setFocus(let isOn):
            if isOn == state.isFocusEnabled { return "Focus auto-reply is already \(isOn ? "on" : "off")." }
            return isOn && !state.hasSlack ? "Connect Slack before you turn on Focus auto-reply." : nil
        case .setVacation(let isOn):
            if isOn == state.isVacationEnabled { return "Vacation Mode is already \(isOn ? "on" : "off")." }
            guard isOn else { return nil }
            if !state.hasSlack { return "Connect Slack before you turn on Vacation Mode." }
            return state.canEnableVacation ? nil : "The return date has passed. Pick a new one first."
        default:
            return nil
        }
    }

    private static func effect(of action: VoiceAction, state: VoiceLiveState) -> String {
        switch action {
        case .setFocus(let isOn): focusEffect(isOn)
        case .setVacation(let isOn): vacationEffect(isOn, state: state)
        default: "Run this command."
        }
    }

    private static func focusEffect(_ isOn: Bool) -> String {
        isOn
            ? "Turn on Focus auto-reply. Beth will answer Slack messages for you."
            : "Turn off Focus auto-reply. Beth will stop answering Slack messages for you."
    }

    private static func vacationEffect(_ isOn: Bool, state: VoiceLiveState) -> String {
        guard isOn else { return "Turn off Vacation Mode. Beth will stop answering Slack messages and mentions for you." }
        let until = state.vacationReturnText.map { " until \($0)" } ?? ""
        return "Turn on Vacation Mode\(until). Beth will answer Slack messages and mentions for you."
    }
}
