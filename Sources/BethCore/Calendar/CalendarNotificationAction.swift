import UserNotifications

public enum CalendarNotificationAction: Sendable, Equatable {
    case join
    case snooze
    case open

    public static let joinIdentifier = "calendar.join"
    public static let snoozeIdentifier = "calendar.snooze"

    public init?(identifier: String) {
        switch identifier {
        case Self.joinIdentifier: self = .join
        case Self.snoozeIdentifier: self = .snooze
        case UNNotificationDefaultActionIdentifier: self = .open
        default: return nil
        }
    }
}
