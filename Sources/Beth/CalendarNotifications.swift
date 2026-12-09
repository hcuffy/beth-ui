import BethCore
import Foundation
import UserNotifications

enum CalendarNotificationAction: Sendable {
    case join
    case snooze
}

struct CalendarNotificationResponse: Sendable {
    let occurrenceKey: String
    let joinUrl: String?
    let action: CalendarNotificationAction
}

enum CalendarNotifications {
    static let threadIdentifier = "calendar"
    static let joinCategoryIdentifier = "calendar.meeting.join"
    static let plainCategoryIdentifier = "calendar.meeting"
    static let joinActionIdentifier = "calendar.join"
    static let snoozeActionIdentifier = "calendar.snooze"
    static let occurrenceKeyKey = "occurrenceKey"
    static let joinUrlKey = "joinUrl"

    static var categories: [UNNotificationCategory] {
        let join = UNNotificationAction(identifier: joinActionIdentifier, title: "Join", options: [])
        let snooze = UNNotificationAction(identifier: snoozeActionIdentifier, title: "Snooze 1 min", options: [])
        return [
            UNNotificationCategory(identifier: joinCategoryIdentifier, actions: [join, snooze], intentIdentifiers: []),
            UNNotificationCategory(identifier: plainCategoryIdentifier, actions: [snooze], intentIdentifiers: []),
        ]
    }

    static func isCalendarCategory(_ identifier: String) -> Bool {
        identifier == joinCategoryIdentifier || identifier == plainCategoryIdentifier
    }

    static func action(for identifier: String) -> CalendarNotificationAction? {
        switch identifier {
        case joinActionIdentifier: .join
        case snoozeActionIdentifier: .snooze
        default: nil
        }
    }
}

extension NotificationService {
    func postCalendarReminder(_ reminder: PendingReminder) async {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.threadIdentifier = CalendarNotifications.threadIdentifier
        content.interruptionLevel = reminder.isTimeSensitive ? .timeSensitive : .active
        content.categoryIdentifier =
            reminder.joinUrl == nil ? CalendarNotifications.plainCategoryIdentifier : CalendarNotifications.joinCategoryIdentifier
        var information: [String: String] = [CalendarNotifications.occurrenceKeyKey: reminder.key]
        if let joinUrl = reminder.joinUrl { information[CalendarNotifications.joinUrlKey] = joinUrl.absoluteString }
        content.userInfo = information
        guard !isSilenced(content) else { return }
        try? await center.add(UNNotificationRequest(identifier: reminder.key, content: content, trigger: nil))
    }

    func withdrawCalendarReminders(keys: [String]) {
        center?.removeDeliveredNotifications(withIdentifiers: keys)
        center?.removePendingNotificationRequests(withIdentifiers: keys)
    }
}

@MainActor
final class UserNotificationReminderPoster: ReminderPoster {
    func post(_ reminder: PendingReminder) {
        Task { await NotificationService.shared.postCalendarReminder(reminder) }
    }

    func withdraw(keys: [String]) {
        NotificationService.shared.withdrawCalendarReminders(keys: keys)
    }
}
