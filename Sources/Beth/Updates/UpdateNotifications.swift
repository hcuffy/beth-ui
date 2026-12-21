import BethCore
import Foundation
import UserNotifications

enum UpdateNotifications {
    static let threadIdentifier = "updates"
}

extension NotificationService {
    func postUpdateAvailable(_ release: UpdateRelease) async {
        let content = UNMutableNotificationContent()
        content.title = "Beth \(release.version) is available"
        content.body = "Open Beth to update. Settings → General has the details."
        content.threadIdentifier = UpdateNotifications.threadIdentifier
        await deliver(UNNotificationRequest(identifier: "update.\(release.tag)", content: content, trigger: nil))
    }
}
