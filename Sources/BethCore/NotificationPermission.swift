import Foundation

public enum NotificationPermissionState: Equatable, Sendable {
    case notAsked
    case denied
    case granted
}

public enum NotificationPermissionAction: Equatable, Sendable {
    case askForPermission
    case openSystemSettings
}

public struct NotificationPermissionNotice: Equatable, Sendable {
    public let message: String
    public let buttonTitle: String
    public let action: NotificationPermissionAction
}

public enum NotificationPermissionPolicy {
    public static func notice(for state: NotificationPermissionState) -> NotificationPermissionNotice? {
        switch state {
        case .granted:
            nil
        case .notAsked:
            NotificationPermissionNotice(
                message: "Beth has not asked macOS for permission to show notifications yet, so none can appear.",
                buttonTitle: "Allow notifications", action: .askForPermission)
        case .denied:
            NotificationPermissionNotice(
                message: "macOS is blocking notifications from Beth. Turn them on in System Settings under Notifications.",
                buttonTitle: "Open Notifications settings", action: .openSystemSettings)
        }
    }

    public static func shouldRequestBeforeDelivery(state: NotificationPermissionState, hasRequested: Bool) -> Bool {
        state == .notAsked && !hasRequested
    }
}
