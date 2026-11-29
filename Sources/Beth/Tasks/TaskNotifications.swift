import BethCore
import Foundation
import UserNotifications

enum TaskNotificationAction: Sendable {
    case show
    case start
    case open
}

struct TaskNotificationResponse: Sendable {
    let itemId: String?
    let action: TaskNotificationAction
}

enum TaskNotifications {
    static let categoryIdentifier = "task.assigned"
    static let openOnlyCategoryIdentifier = "task.openOnly"
    static let summaryCategoryIdentifier = "task.summary"
    static let startActionIdentifier = "task.start"
    static let openActionIdentifier = "task.open"
    static let threadIdentifier = "tasks"
    static let itemIdKey = "taskItemId"
    static let bodyLimit = 200
    static let individualLimit = 3

    static var categories: [UNNotificationCategory] {
        let start = UNNotificationAction(identifier: startActionIdentifier, title: "Start", options: [.foreground])
        let open = UNNotificationAction(identifier: openActionIdentifier, title: "Open", options: [])
        return [
            UNNotificationCategory(identifier: categoryIdentifier, actions: [start, open], intentIdentifiers: []),
            UNNotificationCategory(identifier: openOnlyCategoryIdentifier, actions: [open], intentIdentifiers: []),
            UNNotificationCategory(identifier: summaryCategoryIdentifier, actions: [], intentIdentifiers: []),
        ]
    }

    static func isTaskCategory(_ identifier: String) -> Bool {
        [categoryIdentifier, openOnlyCategoryIdentifier, summaryCategoryIdentifier].contains(identifier)
    }

    static func categoryIdentifier(for item: WorkItem) -> String {
        item.kind == .issue ? categoryIdentifier : openOnlyCategoryIdentifier
    }

    static func action(for identifier: String) -> TaskNotificationAction {
        switch identifier {
        case startActionIdentifier: .start
        case openActionIdentifier: .open
        default: .show
        }
    }

    static func title(for item: WorkItem) -> String {
        item.kind == .reviewRequest ? "Review requested" : "Issue assigned"
    }

    static func body(for item: WorkItem) -> String {
        String(ControlCharacterSanitizer.singleLine("\(item.source.displayName) \(item.identifier): \(item.title)").prefix(bodyLimit))
    }

    static func notifiableItems(_ items: [WorkItem]) -> [WorkItem] {
        items.filter { TaskListGrouping.menuBarKinds.contains($0.kind) }
    }
}

extension NotificationService {
    func postTask(_ item: WorkItem) async {
        guard center != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = TaskNotifications.title(for: item)
        content.body = TaskNotifications.body(for: item)
        content.sound = .default
        content.threadIdentifier = TaskNotifications.threadIdentifier
        content.categoryIdentifier = TaskNotifications.categoryIdentifier(for: item)
        content.userInfo = [TaskNotifications.itemIdKey: item.id]
        await deliver(UNNotificationRequest(identifier: "task.\(item.id)", content: content, trigger: nil))
    }

    func postTaskComment(_ item: WorkItem) async {
        guard center != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "New comment"
        content.body = String(TaskAttentionText.newCommentBody(for: item).prefix(TaskNotifications.bodyLimit))
        content.sound = .default
        content.threadIdentifier = TaskNotifications.threadIdentifier
        content.categoryIdentifier = TaskNotifications.openOnlyCategoryIdentifier
        content.userInfo = [TaskNotifications.itemIdKey: item.id]
        await deliver(UNNotificationRequest(identifier: "task.comment.\(item.id)", content: content, trigger: nil))
    }

    func postTaskSummary(extraCount: Int) async {
        guard center != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "More tasks assigned"
        content.body = "\(extraCount) more tasks are waiting in Beth."
        content.sound = .default
        content.threadIdentifier = TaskNotifications.threadIdentifier
        content.categoryIdentifier = TaskNotifications.summaryCategoryIdentifier
        await deliver(UNNotificationRequest(identifier: "task.summary", content: content, trigger: nil))
    }
}
