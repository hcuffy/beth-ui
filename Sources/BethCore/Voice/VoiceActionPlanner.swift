import Foundation

public enum VoiceTimerState: Equatable, Sendable {
    case unknown
    case stopped
    case running(TMetricTimer)
}

public struct VoiceLiveState: Equatable, Sendable {
    public var hasSlack = false
    public var isFocusEnabled = false
    public var isVacationEnabled = false
    public var canEnableVacation = true
    public var vacationReturnText: String?
    public var section: VoiceSection?
    public var hasTMetric = false
    public var timer: VoiceTimerState = .unknown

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
        if isTimer(action), asked.timer != current.timer { return "The timer changed. Say the command again." }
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
        case .inbox:
            return state.section == .inbox ? nil : "Open the Inbox first."
        case .selectRow:
            return VoiceRows.isNumbered(state.section) ? nil : "This screen has no numbered rows."
        case .setFilter, .clearFilter:
            return ViewFilters.isFilterable(state.section) ? nil : "This screen has no filter."
        case .startTimer(let note):
            if TimerNote.limited(note).isEmpty { return "Beth did not hear what to track." }
            return timerRefusal(state)
        case .stopTimer:
            return timerRefusal(state) ?? (state.timer == .stopped ? "No timer is running." : nil)
        default:
            return nil
        }
    }

    public static func isTimer(_ action: VoiceAction) -> Bool {
        switch action {
        case .startTimer, .stopTimer: true
        default: false
        }
    }

    private static func timerRefusal(_ state: VoiceLiveState) -> String? {
        if !state.hasTMetric { return "Link a TMetric server first." }
        return state.timer == .unknown ? "Beth could not read the timer." : nil
    }

    private static func startEffect(_ note: String, state: VoiceLiveState) -> String {
        let start = "Start the TMetric timer for \"\(TimerNote.limited(note))\"."
        guard case .running(let timer) = state.timer else { return start }
        return "\(start) The running timer \"\(name(of: timer))\" stops first."
    }

    private static func stopEffect(_ state: VoiceLiveState) -> String {
        guard case .running(let timer) = state.timer else { return "Stop the running TMetric timer." }
        return "Stop the running TMetric timer \"\(name(of: timer))\"."
    }

    private static func name(of timer: TMetricTimer) -> String {
        TimerNote.limited(ControlCharacterSanitizer.singleLine(timer.taskName))
    }

    private static func effect(of action: VoiceAction, state: VoiceLiveState) -> String {
        switch action {
        case .setFocus(let isOn): focusEffect(isOn)
        case .setVacation(let isOn): vacationEffect(isOn, state: state)
        case .startTimer(let note): startEffect(note, state: state)
        case .stopTimer: stopEffect(state)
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
