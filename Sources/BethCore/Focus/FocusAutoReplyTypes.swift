import Foundation

public struct FocusPendingEntry: Codable, Equatable, Identifiable, Sendable {
    public var channelId: String
    public var incomingMessageTs: String
    public var senderUserId: String
    public var senderDisplayName: String
    public var autoReplyTs: String
    public var createdAt: Date
    public var lastNudgedAt: Date?
    var replyDigests: [String]?

    public var id: String { "focus:\(channelId)" }
    public var incomingDate: Date { SlackTimestamp.date(incomingMessageTs) }

    public init(
        channelId: String, incomingMessageTs: String, senderUserId: String, senderDisplayName: String, autoReplyTs: String,
        createdAt: Date
    ) {
        self.channelId = channelId
        self.incomingMessageTs = incomingMessageTs
        self.senderUserId = senderUserId
        self.senderDisplayName = senderDisplayName
        self.autoReplyTs = autoReplyTs
        self.createdAt = createdAt
    }
}

public enum FocusTimerState: Equatable, Sendable {
    case running(taskName: String, startTime: Date?)
    case stopped

    public init(timer: TMetricTimer) {
        let hasProject = !(timer.projectName ?? "").isEmpty
        let name = timer.taskName == TMetricTimerParser.placeholderTaskName && hasProject ? (timer.projectName ?? "") : timer.taskName
        self = .running(taskName: name, startTime: timer.startTime)
    }
}

public enum FocusSwitchEvent: Equatable, Sendable {
    case changedTask
    case started
    case stopped
}

public enum FocusSlackProblem: Equatable, Sendable {
    case notConnected
    case needsSendScope
    case message(String)
}

public enum FocusStatus: Equatable, Sendable {
    case off
    case problem(FocusSlackProblem)
    case watching(FocusTimerState, timerProblem: String?)

    public var line: String {
        switch self {
        case .off: "Off"
        case .problem(.notConnected): "Add a Slack token in Settings → Accounts."
        case .problem(.needsSendScope): "Focus auto-reply needs the Slack chat:write scope."
        case .problem(.message(let message)): message
        case .watching(let state, let timerProblem): "On · " + Self.timerText(state, problem: timerProblem)
        }
    }

    private static func timerText(_ state: FocusTimerState, problem: String?) -> String {
        if let problem { return "no timer (\(problem))" }
        switch state {
        case .running(let taskName, _): return "timer: \(taskName)"
        case .stopped: return "no timer"
        }
    }
}

public struct FocusReminder: Equatable, Sendable {
    public var names: [String]
    public var phrase: String

    public init(names: [String], phrase: String) {
        self.names = names
        self.phrase = phrase
    }
}

public struct FocusPendingState: Equatable, Sendable {
    public var focusStartedAt: Date?
    public var teamId: String?
    public var entries: [FocusPendingEntry]
    public var dismissedThrough: [String: String] = [:]
    public var handledChannelIds: Set<String> = []
    var attempts: [String: FocusSendAttempt] = [:]

    public init(focusStartedAt: Date? = nil, teamId: String? = nil, entries: [FocusPendingEntry] = []) {
        self.focusStartedAt = focusStartedAt
        self.teamId = teamId
        self.entries = entries
    }
}

public enum TMetricTimerReading: Equatable, Sendable {
    case running(TMetricTimer)
    case stopped
    case unavailable(String)
}
