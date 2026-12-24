import Foundation

struct SlackEnvelope: Decodable, Sendable {
    var ok: Bool
    var error: String?
    var needed: String?
}

struct SlackAuthWire: Decodable, Equatable, Sendable {
    var userId: String
    var teamId: String
    var team: String?
    var url: String?
}

struct SlackCursorWire: Decodable, Equatable, Sendable {
    var nextCursor: String?
}

struct SlackChannelWire: Decodable, Equatable, Sendable {
    var id: String
    var user: String?
    var name: String?
    var isMpim: Bool?
    var isExtShared: Bool?
    var isShared: Bool?
    var contextTeamId: String?
    var updated: Double?
    var unreadCountDisplay: Int?
    var lastRead: String?
}

struct SlackChannelListWire: Decodable, Equatable, Sendable {
    var channels: [SlackChannelWire]?
    var responseMetadata: SlackCursorWire?
}

struct SlackChannelInfoWire: Decodable, Equatable, Sendable {
    var channel: SlackChannelWire
}

struct SlackMessageWire: Decodable, Equatable, Sendable {
    var ts: String
    var user: String?
    var username: String?
    var text: String?
    var botId: String?
    var subtype: String?
    var appId: String?
}

struct SlackPostMessageWire: Decodable, Equatable, Sendable {
    var ts: String?
    var channel: String?
}

struct SlackHistoryWire: Decodable, Equatable, Sendable {
    var messages: [SlackMessageWire]?
    var responseMetadata: SlackCursorWire?
}

struct SlackSearchChannelWire: Decodable, Equatable, Sendable {
    var id: String
    var name: String?
    var isIm: Bool?
    var isMpim: Bool?
    var isExtShared: Bool?
}

struct SlackSearchMatchWire: Decodable, Equatable, Sendable {
    var ts: String
    var user: String?
    var username: String?
    var text: String?
    var permalink: String?
    var botId: String?
    var appId: String?
    var subtype: String?
    var threadTs: String?
    var channel: SlackSearchChannelWire
}

struct SlackSearchPagingWire: Decodable, Equatable, Sendable {
    var pages: Int?
}

struct SlackSearchMessagesWire: Decodable, Equatable, Sendable {
    var matches: [SlackSearchMatchWire]?
    var paging: SlackSearchPagingWire?
}

struct SlackSearchWire: Decodable, Equatable, Sendable {
    var messages: SlackSearchMessagesWire?
}

struct SlackUserProfileWire: Decodable, Equatable, Sendable {
    var displayName: String?
    var realName: String?
}

struct SlackUserWire: Decodable, Equatable, Sendable {
    var teamId: String?
    var isStranger: Bool?
    var name: String?
    var realName: String?
    var profile: SlackUserProfileWire?
}

struct SlackUserInfoWire: Decodable, Equatable, Sendable {
    var user: SlackUserWire
}
