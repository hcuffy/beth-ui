import Foundation

struct FocusScanInput {
    var channel: SlackDirectChannel
    var messages: [SlackDirectMessage]
    var ownUserId: String
    var focusStartedAt: Date
    var dismissedThroughValue: Double = 0
}

enum FocusDirectMessageFilter {
    static let slackbotUserId = "USLACKBOT"

    static func isEligible(_ channel: SlackDirectChannel, ownUserId: String) -> Bool {
        guard channel.id.hasPrefix("D"), !channel.isExtShared, let otherUserId = channel.userId else { return false }
        return otherUserId != ownUserId && otherUserId != slackbotUserId
    }

    static func triggeringMessage(_ input: FocusScanInput) -> SlackDirectMessage? {
        guard isEligible(input.channel, ownUserId: input.ownUserId) else { return nil }
        let chronological = input.messages.sorted { SlackTimestamp.value($0.ts) < SlackTimestamp.value($1.ts) }
        let lastOwnValue = chronological.filter { $0.userId == input.ownUserId }.map { SlackTimestamp.value($0.ts) }.max() ?? 0
        let startedValue = max(input.focusStartedAt.timeIntervalSince1970, input.dismissedThroughValue)
        return chronological.first { message in
            let value = SlackTimestamp.value(message.ts)
            return message.isFromPerson && message.userId == input.channel.userId && value > lastOwnValue && value > startedValue
        }
    }
}

enum FocusReplyCheck {
    static func hasReplied(_ entry: FocusPendingEntry, in messages: [SlackDirectMessage], ownUserId: String) -> Bool {
        let incomingValue = SlackTimestamp.value(entry.incomingMessageTs)
        return messages.contains { message in
            message.userId == ownUserId && message.ts != entry.autoReplyTs && SlackTimestamp.value(message.ts) > incomingValue
                && entry.replyDigests?.contains(FocusSendAttempt.digest(of: message.text)) != true
        }
    }
}

enum FocusSwitchDetector {
    static func detect(previous: FocusTimerState?, current: FocusTimerState) -> FocusSwitchEvent? {
        guard let previous, previous != current else { return nil }
        switch (previous, current) {
        case (.stopped, .running): return .started
        case (.running, .stopped): return .stopped
        default: return .changedTask
        }
    }
}

public enum FocusReminderPhrase {
    public static let nameLimit = 40
    public static let maximumNames = 5

    public static func text(names: [String]) -> String? {
        let cleaned = names.map { String(ControlCharacterSanitizer.singleLine($0).prefix(nameLimit)) }.filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return nil }
        let shown = Array(cleaned.prefix(maximumNames))
        let others = cleaned.count - shown.count
        var parts = shown
        if others > 0 { parts.append(others == 1 ? "1 other" : "\(others) others") }
        let list = parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts[parts.count - 1]
        return "You're switching tasks. You haven't replied to \(list) on Slack."
    }
}

public enum FocusBannerText {
    public static let maximumNames = 3

    public static func message(names: [String]) -> String {
        let cleaned = names.map { String(ControlCharacterSanitizer.singleLine($0).prefix(FocusReminderPhrase.nameLimit)) }.filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return "Waiting for your reply" }
        let shown = Array(cleaned.prefix(maximumNames))
        let others = cleaned.count - shown.count
        var parts = shown
        if others > 0 { parts.append(others == 1 ? "1 other" : "\(others) others") }
        let list = parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts[parts.count - 1]
        return "Waiting for your reply: " + list
    }
}
