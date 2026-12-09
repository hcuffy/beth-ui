import BethCore
import Foundation
import UserNotifications

struct AgentNotificationResponse: Sendable {
    let sessionId: String
    let paneId: String?
    let wantsJump: Bool
}

enum AgentNotifications {
    static let threadPrefix = "agents."
    static let categoryIdentifier = "agent.attention"
    static let jumpActionIdentifier = "agent.jump"
    static let sessionIdKey = "sessionId"
    static let paneIdKey = "paneId"

    static func title(for event: AttentionEvent) -> String {
        event.status == .needsPermission ? "\(event.title) needs permission" : "\(event.title) is waiting for you"
    }
}

extension NotificationService {
    func registerCategories() {
        let jump = UNNotificationAction(identifier: AgentNotifications.jumpActionIdentifier, title: "Jump", options: [.foreground])
        let category = UNNotificationCategory(identifier: AgentNotifications.categoryIdentifier, actions: [jump], intentIdentifiers: [])
        center?.setNotificationCategories(
            Set(
                [category] + CalendarNotifications.categories + TaskNotifications.categories + SlackNotifications.categories
                    + McpWidgetNotifications.categories + ConnectorNotifications.categories))
    }

    func postAttention(_ event: AttentionEvent) async {
        guard center != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = AgentNotifications.title(for: event)
        content.body = "Claude Code · \(event.configLabel)"
        content.sound = .default
        content.threadIdentifier = AgentNotifications.threadPrefix + event.configLabel
        content.categoryIdentifier = AgentNotifications.categoryIdentifier
        var information: [String: String] = [AgentNotifications.sessionIdKey: event.sessionId]
        if let paneId = event.paneId { information[AgentNotifications.paneIdKey] = paneId }
        content.userInfo = information
        await deliver(UNNotificationRequest(identifier: event.sessionId, content: content, trigger: nil))
    }
}
