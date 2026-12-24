import BethCore
import SwiftUI

struct NotificationsSettingsView: View {
    @Bindable var settings: AppSettings
    let focusCoordinator: FocusCoordinator
    @State private var notificationMessage = ""

    var body: some View {
        Form {
            Section("Notifications") {
                NotificationPermissionNoticeView()
                Toggle("Notify when a task is assigned to me", isOn: $settings.notifyWhenTaskAssigned)
                    .tooltip("Shows a notification when a task is assigned to you.")
                Toggle("Notify about new Slack messages and mentions", isOn: $settings.notifyOnSlack)
                    .tooltip("Shows a notification for new Slack messages and mentions.")
                Toggle("MCP widget changes", isOn: $settings.notifyOnMcpWidgetChanges)
                    .tooltip("Shows a notification when the result of an MCP widget changes.")
                Toggle("Show Slack message text in notifications", isOn: $settings.slackNotificationPreview)
                    .disabled(!settings.notifyOnSlack)
                    .tooltip("Off shows only who wrote, not the message text.")
                QuietHoursSettings(settings: settings)
                Button("Send test notification") {
                    Task {
                        let posted = await NotificationService.shared.postTestNotification()
                        notificationMessage = posted ? "Test notification sent." : "Could not send the notification."
                    }
                }
                .tooltip("Posts a notification now to check that notifications work.")
                if !notificationMessage.isEmpty {
                    Text(notificationMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            VacationSettingsSection(coordinator: focusCoordinator.vacation)
            FocusSettingsSection(coordinator: focusCoordinator)
            SectionAlertsSettingsView(alerts: settings.alerts)
        }
        .formStyle(.grouped)
    }
}
