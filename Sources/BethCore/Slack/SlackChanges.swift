import Foundation

enum SlackChanges {
    static func newMessages(
        conversations: [SlackUnreadConversation], mentions: [SlackMention], previous: SlackSnapshot?
    ) -> [SlackNewMessage] {
        guard let previous else { return [] }
        let previousStamps = Dictionary(
            previous.conversations.map { ($0.channelId, SlackTimestamp.value($0.timestamp)) }, uniquingKeysWith: max)
        var result: [SlackNewMessage] = []
        var claimed: Set<String> = []
        for conversation in conversations {
            let known = previousStamps[conversation.channelId]
            guard known == nil || SlackTimestamp.value(conversation.timestamp) > (known ?? 0) else { continue }
            let id = "\(conversation.channelId):\(conversation.timestamp)"
            claimed.insert(id)
            result.append(
                SlackNewMessage(
                    id: id, senderName: conversation.senderName, place: conversation.title, preview: conversation.preview,
                    link: conversation.link))
        }
        let previousMentionIds = Set(previous.mentions.map(\.id))
        for mention in mentions where !previousMentionIds.contains(mention.id) {
            let id = "\(mention.channelId):\(mention.timestamp)"
            guard !claimed.contains(id) else { continue }
            result.append(
                SlackNewMessage(id: id, senderName: mention.senderName, place: mention.channelLabel, preview: mention.text, link: mention.link))
        }
        return result
    }
}
