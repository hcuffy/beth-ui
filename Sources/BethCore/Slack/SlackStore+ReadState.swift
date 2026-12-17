import Foundation

extension SlackStore {
    public func markRead(_ items: [SlackItem]) async -> SlackError? {
        var latest: [String: String] = [:]
        var mentionsByChannel: [String: [SlackMention]] = [:]
        for item in items {
            let (channelId, timestamp) = Self.readPosition(of: item)
            if SlackTimestamp.value(timestamp) >= SlackTimestamp.value(latest[channelId] ?? "0") { latest[channelId] = timestamp }
            if case .mention(let mention) = item { mentionsByChannel[channelId, default: []].append(mention) }
        }
        guard let client = dependencies.makeClient() as? any SlackReadMarking else {
            for mention in mentionsByChannel.values.joined() { markSeen(mention) }
            return nil
        }
        var firstError: SlackError?
        var blockedKinds = Set<Character>()
        var didMarkAny = false
        for (channelId, timestamp) in latest.sorted(by: { $0.key < $1.key }) {
            guard let kind = channelId.first else { continue }
            if blockedKinds.contains(kind) {
                markSeen(mentionsByChannel[channelId] ?? [])
                continue
            }
            do {
                try await client.markRead(channelId: channelId, timestamp: timestamp)
                didMarkAny = true
                markSeen(mentionsByChannel[channelId] ?? [])
            } catch {
                firstError = firstError ?? error
                if case .missingScope(let needed) = error {
                    blockedKinds.insert(kind)
                    markSeen(mentionsByChannel[channelId] ?? [])
                    readMarkNotice = "Beth marks Slack items read only on this Mac. The Slack token lacks the \(needed) scope."
                } else if error.isFatalForBatch {
                    break
                }
            }
        }
        if didMarkAny {
            if blockedKinds.isEmpty { readMarkNotice = nil }
            await refresh()
        }
        return firstError
    }

    private func markSeen(_ mentions: [SlackMention]) {
        for mention in mentions { markSeen(mention) }
    }

    private static func readPosition(of item: SlackItem) -> (channelId: String, timestamp: String) {
        switch item {
        case .conversation(let conversation): (conversation.channelId, conversation.timestamp)
        case .mention(let mention): (mention.channelId, mention.timestamp)
        }
    }
}
