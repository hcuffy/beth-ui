import Foundation

public struct SlackDirectChannel: Equatable, Sendable {
    public var id: String
    public var userId: String?
    public var updated: Double
    public var isExtShared = false

    public init(id: String, userId: String?, updated: Double = 0) {
        self.id = id
        self.userId = userId
        self.updated = updated
    }
}

public struct SlackDirectChannelList: Equatable, Sendable {
    public var channels: [SlackDirectChannel]
    public var isTruncated: Bool

    public init(channels: [SlackDirectChannel], isTruncated: Bool = false) {
        self.channels = channels
        self.isTruncated = isTruncated
    }
}

public struct SlackDirectMessage: Equatable, Sendable {
    public var ts: String
    public var userId: String?
    public var botId: String?
    public var appId: String?
    public var subtype: String?
    public var text: String

    public init(
        ts: String, userId: String?, botId: String? = nil, appId: String? = nil, subtype: String? = nil, text: String = ""
    ) {
        self.ts = ts
        self.userId = userId
        self.botId = botId
        self.appId = appId
        self.subtype = subtype
        self.text = text
    }

    public var isFromPerson: Bool {
        userId != nil && botId == nil && appId == nil && subtype == nil
    }
}

public struct SlackOutgoingMessage: Equatable, Sendable {
    public var channelId: String
    public var text: String
    public var threadTs: String?

    public init(channelId: String, text: String, threadTs: String? = nil) {
        self.channelId = channelId
        self.text = text
        self.threadTs = threadTs
    }
}

public protocol SlackDirectMessaging: Sendable {
    func account() async throws(SlackError) -> SlackAccount
    func firstName(ofUserId userId: String) async -> String?
    func displayName(ofUserId userId: String) async -> String
    func directChannelList() async throws(SlackError) -> SlackDirectChannelList
    func messages(in channelId: String, since timestamp: String) async throws(SlackError) -> [SlackDirectMessage]
    func post(_ message: SlackOutgoingMessage) async throws(SlackError) -> String
}

public struct SlackMentionMessage: Equatable, Sendable {
    public var channelId: String
    public var ts: String
    public var threadTs: String?
    public var userId: String?
    public var botId: String?
    public var appId: String?
    public var subtype: String?
    public var text: String
    public var isDirect = false
    public var isExternal = false

    public init(channelId: String, ts: String, userId: String?, text: String = "") {
        self.channelId = channelId
        self.ts = ts
        self.userId = userId
        self.text = text
    }

    public var threadRoot: String { threadTs ?? ts }
    public var isFromPerson: Bool { userId != nil && botId == nil && appId == nil && subtype == nil }
}

extension SlackDirectMessaging {
    public func directChannels() async throws(SlackError) -> [SlackDirectChannel] {
        try await directChannelList().channels
    }
}

public protocol SlackVacationMessaging: SlackDirectMessaging {
    func mentionMessages(ofUserId userId: String, since: Date) async throws(SlackError) -> [SlackMentionMessage]
    func threadMessages(in channelId: String, rootTs: String, since timestamp: String) async throws(SlackError) -> [SlackDirectMessage]
}
