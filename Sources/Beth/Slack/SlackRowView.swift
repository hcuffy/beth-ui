import BethCore
import SwiftUI

struct SlackAvatarView: View {
    let name: String

    var body: some View {
        Text(verbatim: SlackNaming.initials(ControlCharacterSanitizer.singleLine(name)))
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(Color.accentColor.gradient, in: .circle)
            .accessibilityHidden(true)
    }
}

struct SlackConversationRowView: View {
    let conversation: SlackUnreadConversation

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            SlackAvatarView(name: conversation.title)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: ControlCharacterSanitizer.singleLine(conversation.title))
                        .font(.headline)
                        .lineLimit(1)
                    Text(verbatim: String(conversation.unreadCount))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.accentColor, in: .capsule)
                        .accessibilityLabel("\(conversation.unreadCount) unread")
                }
                Text(verbatim: ControlCharacterSanitizer.singleLine(conversation.preview))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Text(conversation.date, format: .relative(presentation: .named))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct SlackMentionRowView: View {
    let mention: SlackMention

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            SlackAvatarView(name: mention.senderName)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: ControlCharacterSanitizer.singleLine("\(mention.channelLabel) · \(mention.senderName)"))
                    .font(.headline)
                    .lineLimit(1)
                Text(verbatim: ControlCharacterSanitizer.singleLine(mention.text))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Text(mention.date, format: .relative(presentation: .named))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
