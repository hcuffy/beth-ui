import Foundation

extension SlackClient: SlackVacationMessaging {
    public func mentionMessages(ofUserId userId: String) async throws(SlackError) -> [SlackMentionMessage] {
        do {
            let wire: SlackSearchWire = try await call(
                "search.messages",
                query: ["query": "<@\(userId)>", "sort": "timestamp", "sort_dir": "desc", "count": String(Self.mentionCount)])
            return (wire.messages?.matches ?? []).map(Self.mentionMessage)
        } catch {
            throw Self.slackError(error)
        }
    }

    static func mentionMessage(_ match: SlackSearchMatchWire) -> SlackMentionMessage {
        var message = SlackMentionMessage(channelId: match.channel.id, ts: match.ts, userId: match.user, text: match.text ?? "")
        message.threadTs = match.threadTs ?? permalinkThreadTs(match.permalink)
        message.botId = match.botId
        message.appId = match.appId
        message.subtype = match.subtype
        message.isDirect = match.channel.isIm == true || match.channel.id.hasPrefix("D")
        message.isExternal = match.channel.isExtShared == true
        return message
    }

    static func permalinkThreadTs(_ permalink: String?) -> String? {
        guard let permalink, let components = URLComponents(string: permalink) else { return nil }
        let value = components.queryItems?.first { $0.name == "thread_ts" }?.value
        return value.flatMap { Double($0) == nil ? nil : $0 }
    }
}
