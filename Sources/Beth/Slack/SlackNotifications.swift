import BethCore
import Foundation
import UserNotifications

struct SlackNotificationResponse: Sendable {
    let link: String?
}

enum SlackNotifications {
    static let categoryIdentifier = "slack.message"
    static let openActionIdentifier = "slack.open"
    static let threadIdentifier = "slack"
    static let linkKey = "slackLink"
    static let bodyLimit = 200
    static let individualLimit = 3
    static let hiddenPreviewBody = "New message"

    static var categories: [UNNotificationCategory] {
        let open = UNNotificationAction(identifier: openActionIdentifier, title: "Open in Slack", options: [.foreground])
        return [UNNotificationCategory(identifier: categoryIdentifier, actions: [open], intentIdentifiers: [])]
    }

    static func title(for message: SlackNewMessage) -> String {
        let sender = ControlCharacterSanitizer.singleLine(message.senderName)
        let place = ControlCharacterSanitizer.singleLine(message.place)
        return String("\(sender) in \(place)".prefix(bodyLimit))
    }

    static func body(for message: SlackNewMessage, showsPreview: Bool) -> String {
        guard showsPreview else { return hiddenPreviewBody }
        let preview = ControlCharacterSanitizer.singleLine(message.preview)
        return preview.isEmpty ? hiddenPreviewBody : String(preview.prefix(bodyLimit))
    }
}

extension NotificationService {
    func postSlack(_ message: SlackNewMessage, showsPreview: Bool) async {
        guard center != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = SlackNotifications.title(for: message)
        content.body = SlackNotifications.body(for: message, showsPreview: showsPreview)
        content.sound = .default
        content.threadIdentifier = SlackNotifications.threadIdentifier
        content.categoryIdentifier = SlackNotifications.categoryIdentifier
        content.userInfo = [SlackNotifications.linkKey: message.link.absoluteString]
        await deliver(UNNotificationRequest(identifier: "slack.\(message.id)", content: content, trigger: nil))
    }

    func postSlackSummary(extraCount: Int) async {
        guard center != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "More Slack messages"
        content.body = "\(extraCount) more new Slack messages."
        content.sound = .default
        content.threadIdentifier = SlackNotifications.threadIdentifier
        content.categoryIdentifier = SlackNotifications.categoryIdentifier
        await deliver(UNNotificationRequest(identifier: "slack.summary", content: content, trigger: nil))
    }
}
