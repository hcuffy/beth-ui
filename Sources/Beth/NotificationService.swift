import BethCore
import Foundation
import Synchronization
import UserNotifications

@MainActor
final class NotificationService {
    static let shared = NotificationService()

    let delegate = NotificationPresentationDelegate()

    var quietHours: @MainActor () -> QuietHours = { QuietHours() }
    var allowsNotifications: @MainActor (AlertArea) -> Bool = { _ in true }

    private var hasRequestedAuthorization = false
    private var authorizationCheck: Task<Void, Never>?

    func isSilenced(_ content: UNNotificationContent) -> Bool {
        let areas: [String: AlertArea] = [
            TaskNotifications.threadIdentifier: .tasks,
            SlackNotifications.threadIdentifier: .slack, CalendarNotifications.threadIdentifier: .calendar,
            McpWidgetNotifications.threadIdentifier: .mcp,
        ]
        let isAgent = content.threadIdentifier.hasPrefix(AgentNotifications.threadPrefix)
        guard let area = isAgent ? .agents : areas[content.threadIdentifier] else { return false }
        return !allowsNotifications(area)
    }

    var center: UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? UNUserNotificationCenter.current() : nil
    }

    func installDelegate() {
        center?.delegate = delegate
    }

    func requestAuthorization() async -> Bool {
        guard let center else {
            return false
        }
        hasRequestedAuthorization = true
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    @discardableResult
    func deliver(_ request: UNNotificationRequest) async -> Bool {
        let state = NotificationDeliveryState(isQuiet: quietHours().isQuiet(at: Date()), isSilenced: isSilenced(request.content))
        guard let center, NotificationDeliveryPolicy.delivers(category: request.content.categoryIdentifier, state: state) else { return false }
        await ensureAuthorizationRequested()
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    func permissionState() async -> NotificationPermissionState? {
        guard let center else { return nil }
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: return .notAsked
        case .denied: return .denied
        default: return .granted
        }
    }

    func ensureAuthorizationRequested() async {
        if authorizationCheck == nil {
            authorizationCheck = Task {
                guard let state = await permissionState(),
                    NotificationPermissionPolicy.shouldRequestBeforeDelivery(state: state, hasRequested: hasRequestedAuthorization)
                else { return }
                _ = await requestAuthorization()
            }
        }
        await authorizationCheck?.value
    }

    func isAuthorized() async -> Bool {
        guard let center else { return false }
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }

    func postTestNotification() async -> Bool {
        guard let center else {
            return false
        }
        let content = UNMutableNotificationContent()
        content.title = "Beth"
        content.body = "Notifications are working."
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }
}

typealias AgentResponseHandler = @MainActor @Sendable (AgentNotificationResponse) -> Void
typealias CalendarResponseHandler = @MainActor @Sendable (CalendarNotificationResponse) -> Void
typealias SlackResponseHandler = @MainActor @Sendable (SlackNotificationResponse) -> Void
typealias TaskResponseHandler = @MainActor @Sendable (TaskNotificationResponse) -> Void

final class NotificationPresentationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private let handler = Mutex<AgentResponseHandler?>(nil)

    private let calendarHandler = Mutex<CalendarResponseHandler?>(nil)

    private let taskHandler = Mutex<TaskResponseHandler?>(nil)

    private let slackHandler = Mutex<SlackResponseHandler?>(nil)

    private let mcpWidgetHandler = Mutex<McpWidgetResponseHandler?>(nil)

    private let connectorHandler = Mutex<ConnectorResponseHandler?>(nil)

    func setConnectorResponseHandler(_ newHandler: @escaping ConnectorResponseHandler) {
        connectorHandler.withLock { $0 = newHandler }
    }

    func setMcpWidgetResponseHandler(_ newHandler: @escaping McpWidgetResponseHandler) {
        mcpWidgetHandler.withLock { $0 = newHandler }
    }

    func setSlackResponseHandler(_ newHandler: @escaping SlackResponseHandler) {
        slackHandler.withLock { $0 = newHandler }
    }

    func setTaskResponseHandler(_ newHandler: @escaping TaskResponseHandler) {
        taskHandler.withLock { $0 = newHandler }
    }

    func setAgentResponseHandler(_ newHandler: @escaping AgentResponseHandler) {
        handler.withLock { $0 = newHandler }
    }

    func setCalendarResponseHandler(_ newHandler: @escaping CalendarResponseHandler) {
        calendarHandler.withLock { $0 = newHandler }
    }

    private func calendarResponse(from response: UNNotificationResponse) -> CalendarNotificationResponse? {
        let content = response.notification.request.content
        guard CalendarNotifications.isCalendarCategory(content.categoryIdentifier),
            let action = CalendarNotificationAction(identifier: response.actionIdentifier),
            let key = content.userInfo[CalendarNotifications.occurrenceKeyKey] as? String
        else { return nil }
        return CalendarNotificationResponse(
            occurrenceKey: key, joinUrl: content.userInfo[CalendarNotifications.joinUrlKey] as? String, action: action)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if CalendarNotifications.isCalendarCategory(response.notification.request.content.categoryIdentifier) {
            guard let calendarResponse = calendarResponse(from: response) else { return }
            let current = calendarHandler.withLock { $0 }
            await MainActor.run { current?(calendarResponse) }
            return
        }
        if response.notification.request.content.categoryIdentifier == ConnectorNotifications.categoryIdentifier {
            guard let connectorResponse = ConnectorNotifications.response(from: response) else { return }
            let current = connectorHandler.withLock { $0 }
            await MainActor.run { current?(connectorResponse) }
            return
        }
        if response.notification.request.content.categoryIdentifier == McpWidgetNotifications.categoryIdentifier {
            let current = mcpWidgetHandler.withLock { $0 }
            await MainActor.run { current?(McpWidgetNotificationResponse()) }
            return
        }
        if response.notification.request.content.categoryIdentifier == SlackNotifications.categoryIdentifier {
            let link = response.notification.request.content.userInfo[SlackNotifications.linkKey] as? String
            let current = slackHandler.withLock { $0 }
            await MainActor.run { current?(SlackNotificationResponse(link: link)) }
            return
        }
        if TaskNotifications.isTaskCategory(response.notification.request.content.categoryIdentifier) {
            let itemId = response.notification.request.content.userInfo[TaskNotifications.itemIdKey] as? String
            let action = TaskNotifications.action(for: response.actionIdentifier)
            let current = taskHandler.withLock { $0 }
            await MainActor.run { current?(TaskNotificationResponse(itemId: itemId, action: action)) }
            return
        }
        let information = response.notification.request.content.userInfo
        guard let sessionId = information[AgentNotifications.sessionIdKey] as? String else { return }
        let paneId = information[AgentNotifications.paneIdKey] as? String
        let wantsJump = response.actionIdentifier == AgentNotifications.jumpActionIdentifier
        let current = handler.withLock { $0 }
        await MainActor.run {
            current?(AgentNotificationResponse(sessionId: sessionId, paneId: paneId, wantsJump: wantsJump))
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
