import Foundation

public enum SlackConversationKind: String, Equatable, Sendable {
    case directMessage
    case groupMessage
}

public struct SlackAccount: Equatable, Sendable {
    public var userId: String
    public var teamId: String
    public var teamName: String
    public var url: String
    public var grantedScopes: Set<String>?

    public init(userId: String, teamId: String, teamName: String, url: String, grantedScopes: Set<String>? = nil) {
        self.userId = userId
        self.teamId = teamId
        self.teamName = teamName
        self.url = url
        self.grantedScopes = grantedScopes
    }
}

public struct SlackUnreadConversation: Identifiable, Equatable, Sendable {
    public var channelId: String
    public var kind: SlackConversationKind
    public var title: String
    public var senderName: String
    public var unreadCount: Int
    public var preview: String
    public var timestamp: String
    public var link: URL

    public var id: String { "dm:\(channelId)" }
    public var date: Date { SlackTimestamp.date(timestamp) }

    public init(channelId: String, kind: SlackConversationKind, title: String, link: URL) {
        self.channelId = channelId
        self.kind = kind
        self.title = title
        self.link = link
        senderName = ""
        unreadCount = 0
        preview = ""
        timestamp = "0"
    }
}

public struct SlackMention: Identifiable, Equatable, Sendable {
    public var channelId: String
    public var channelLabel: String
    public var senderName: String
    public var text: String
    public var timestamp: String
    public var link: URL

    public var id: String { "mention:\(channelId):\(timestamp)" }
    public var date: Date { SlackTimestamp.date(timestamp) }

    public init(channelId: String, timestamp: String, link: URL) {
        self.channelId = channelId
        self.timestamp = timestamp
        self.link = link
        channelLabel = ""
        senderName = ""
        text = ""
    }
}

public enum SlackItem: Identifiable, Equatable, Sendable {
    case conversation(SlackUnreadConversation)
    case mention(SlackMention)

    public var id: String {
        switch self {
        case .conversation(let conversation): conversation.id
        case .mention(let mention): mention.id
        }
    }

    public var link: URL {
        switch self {
        case .conversation(let conversation): conversation.link
        case .mention(let mention): mention.link
        }
    }

    public var date: Date {
        switch self {
        case .conversation(let conversation): conversation.date
        case .mention(let mention): mention.date
        }
    }

    public var senderName: String {
        switch self {
        case .conversation(let conversation): conversation.senderName
        case .mention(let mention): mention.senderName
        }
    }

    public var place: String {
        switch self {
        case .conversation(let conversation): conversation.title
        case .mention(let mention): mention.channelLabel
        }
    }

    public var text: String {
        switch self {
        case .conversation(let conversation): conversation.preview
        case .mention(let mention): mention.text
        }
    }
}

public struct SlackSnapshot: Equatable, Sendable {
    public var account: SlackAccount
    public var conversations: [SlackUnreadConversation]
    public var mentions: [SlackMention]
    public var problems: [String]

    public init(account: SlackAccount, conversations: [SlackUnreadConversation], mentions: [SlackMention], problems: [String] = []) {
        self.account = account
        self.conversations = conversations
        self.mentions = mentions
        self.problems = problems
    }
}

public protocol SlackReading: Sendable {
    func snapshot() async throws(SlackError) -> SlackSnapshot
}

public protocol SlackReadMarking: SlackReading {
    func markRead(channelId: String, timestamp: String) async throws(SlackError)
}

public enum SlackState: Equatable, Sendable {
    case notConfigured
    case loading
    case loaded
    case failed(message: String)
}

public struct SlackNewMessage: Identifiable, Equatable, Sendable {
    public var id: String
    public var senderName: String
    public var place: String
    public var preview: String
    public var link: URL
}

public enum SlackTimestamp {
    public static func value(_ timestamp: String) -> Double {
        Double(timestamp) ?? 0
    }

    public static func date(_ timestamp: String) -> Date {
        Date(timeIntervalSince1970: value(timestamp))
    }
}
