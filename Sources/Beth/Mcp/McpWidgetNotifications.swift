import BethCore
import Foundation
import UserNotifications

struct McpWidgetNotificationResponse: Sendable {}

typealias McpWidgetResponseHandler = @MainActor @Sendable (McpWidgetNotificationResponse) -> Void

enum McpWidgetNotifications {
    static let categoryIdentifier = "mcp.widget"
    static let threadIdentifier = "mcp-widgets"
    static let body = "Open Beth to see the new result."
    static let titleLimit = 80

    static var categories: [UNNotificationCategory] {
        [UNNotificationCategory(identifier: categoryIdentifier, actions: [], intentIdentifiers: [])]
    }

    static func title(for widget: McpWidget) -> String {
        "\(String(ControlCharacterSanitizer.singleLine(widget.title).prefix(titleLimit))) changed"
    }
}

extension NotificationService {
    func postMcpWidgetChange(_ widget: McpWidget) async {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = McpWidgetNotifications.title(for: widget)
        content.body = McpWidgetNotifications.body
        content.sound = .default
        content.threadIdentifier = McpWidgetNotifications.threadIdentifier
        content.categoryIdentifier = McpWidgetNotifications.categoryIdentifier
        guard !isSilenced(content) else { return }
        try? await center.add(UNNotificationRequest(identifier: "mcp.widget.\(widget.id.uuidString)", content: content, trigger: nil))
    }
}
