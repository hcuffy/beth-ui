import BethCore
import Foundation
import UserNotifications

struct ConnectorNotificationResponse: Sendable {
    let id: String
    let isApproved: Bool
}

typealias ConnectorResponseHandler = @MainActor @Sendable (ConnectorNotificationResponse) -> Void

enum ConnectorNotifications {
    static let categoryIdentifier = NotificationDeliveryPolicy.approvalCategory
    static let approveActionIdentifier = "connector.approve"
    static let rejectActionIdentifier = "connector.reject"
    static let approvalIdKey = "approvalId"

    static var categories: [UNNotificationCategory] {
        let approve = UNNotificationAction(identifier: approveActionIdentifier, title: "Approve", options: [.authenticationRequired])
        let reject = UNNotificationAction(identifier: rejectActionIdentifier, title: "Reject", options: [.destructive])
        return [UNNotificationCategory(identifier: categoryIdentifier, actions: [approve, reject], intentIdentifiers: [])]
    }

    static func response(from response: UNNotificationResponse) -> ConnectorNotificationResponse? {
        let content = response.notification.request.content
        guard let id = content.userInfo[approvalIdKey] as? String else { return nil }
        switch response.actionIdentifier {
        case approveActionIdentifier: return ConnectorNotificationResponse(id: id, isApproved: true)
        case rejectActionIdentifier: return ConnectorNotificationResponse(id: id, isApproved: false)
        default: return nil
        }
    }
}

extension NotificationService {
    func postConnectorApproval(_ prompt: ConnectorApprovalPrompt) async -> Bool {
        guard await isAuthorized() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Remote connector wants to \(prompt.title.lowercased())"
        content.body = prompt.summary
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = ConnectorNotifications.categoryIdentifier
        content.userInfo = [ConnectorNotifications.approvalIdKey: prompt.id]
        return await deliver(UNNotificationRequest(identifier: "connector.\(prompt.id)", content: content, trigger: nil))
    }

    func withdrawConnectorApproval(id: String) {
        center?.removeDeliveredNotifications(withIdentifiers: ["connector.\(id)"])
    }
}

@MainActor
final class ConnectorApprovalNotifier: ConnectorApprovalNotifying {
    func post(_ prompt: ConnectorApprovalPrompt) async -> Bool {
        await NotificationService.shared.postConnectorApproval(prompt)
    }

    func withdraw(id: String) {
        NotificationService.shared.withdrawConnectorApproval(id: id)
    }
}
