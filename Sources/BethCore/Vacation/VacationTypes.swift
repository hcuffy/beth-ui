import Foundation

public struct VacationRepliedEntry: Codable, Equatable, Sendable {
    public var key: String
    public var repliedAt: Date

    public init(key: String, repliedAt: Date) {
        self.key = key
        self.repliedAt = repliedAt
    }
}

public struct VacationState: Equatable, Sendable {
    public var startedAt: Date?
    public var replied: [VacationRepliedEntry]
    public var attemptedKeys: Set<String> = []

    public init(startedAt: Date? = nil, replied: [VacationRepliedEntry] = []) {
        self.startedAt = startedAt
        self.replied = replied
    }
}

enum VacationReplyKey {
    static func direct(_ channelId: String) -> String {
        "dm:\(channelId)"
    }

    static func thread(channelId: String, rootTs: String) -> String {
        "thread:\(channelId):\(rootTs)"
    }
}

struct VacationReply {
    var key: String
    var channelId: String
    var incomingTs: String
    var threadTs: String?
    var isThreadVerified = false
}

struct VacationPollContext {
    var client: any SlackVacationMessaging
    var account: SlackAccount
    var session: Int
}

struct VacationSendAttempt {
    var text: String
    var incomingTs: String
    var count = 1
}

enum VacationThreadState {
    case answered
    case delivered
    case unanswered
    case unverifiable
}

public enum VacationStatus: Equatable, Sendable {
    case off
    case paused
    case problem(FocusSlackProblem)
    case active(replies: Int)

    public var line: String {
        switch self {
        case .off: "Off"
        case .paused: "Paused. Beth is not answering Slack messages."
        case .problem(.notConnected): "Add a Slack token in Settings → Accounts."
        case .problem(.needsSendScope): "Vacation Mode needs the Slack chat:write scope."
        case .problem(.message(let message)): message
        case .active(let replies): replies == 0 ? "On" : "On · \(replies) \(replies == 1 ? "reply" : "replies") sent"
        }
    }
}

enum VacationMentionFilter {
    static func isEligible(_ mention: SlackMentionMessage, ownUserId: String, startedAt: Date) -> Bool {
        guard mention.isFromPerson, let userId = mention.userId, userId != ownUserId, userId != FocusDirectMessageFilter.slackbotUserId else {
            return false
        }
        guard !mention.isDirect, !mention.isExternal, !mention.channelId.hasPrefix("D") else { return false }
        guard mention.text.contains("<@\(ownUserId)") else { return false }
        return SlackTimestamp.value(mention.ts) > startedAt.timeIntervalSince1970
    }
}
