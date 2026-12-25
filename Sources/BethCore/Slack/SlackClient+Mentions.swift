import Foundation

extension SlackClient: SlackVacationMessaging {
    public func mentionMessages(ofUserId userId: String, since: Date) async throws(SlackError) -> [SlackMentionMessage] {
        do {
            var messages: [SlackMentionMessage] = []
            var query = ["query": "<@\(userId)>", "sort": "timestamp", "sort_dir": "desc", "count": String(Self.mentionPageSize)]
            for page in 1...Self.mentionPageLimit {
                query["page"] = String(page)
                let wire: SlackSearchWire = try await call("search.messages", query: query)
                let found = (wire.messages?.matches ?? []).map(Self.mentionMessage)
                messages += found
                guard let oldest = found.last, SlackTimestamp.value(oldest.ts) > since.timeIntervalSince1970,
                    page < (wire.messages?.paging?.pages ?? 1)
                else { break }
            }
            return messages
        } catch {
            throw Self.slackError(error)
        }
    }

    public func threadMessages(in channelId: String, rootTs: String, since timestamp: String) async throws(SlackError) -> [SlackDirectMessage] {
        do {
            var messages: [SlackDirectMessage] = []
            var query = ["channel": channelId, "ts": rootTs, "oldest": timestamp, "limit": String(Self.directHistoryLimit)]
            for _ in 0..<Self.threadPageLimit {
                let page: SlackHistoryWire = try await call("conversations.replies", query: query)
                messages += (page.messages ?? []).map(Self.directMessage)
                guard let cursor = page.responseMetadata?.nextCursor, !cursor.isEmpty else { return messages }
                query["cursor"] = cursor
            }
            throw SlackError.remote(code: "thread_too_long")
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
