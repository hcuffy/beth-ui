import AppKit
import BethCore
import SwiftUI

struct GeneralSettingsView: View {
    @Bindable var settings: AppSettings
    @Bindable var projectsStore: ProjectsStore
    let hotkeyHost: GlobalHotkeyHost
    @State private var notificationMessage = ""

    var body: some View {
        Form {
            Section("Startup") {
                LaunchAtLoginToggle()
                Toggle("Show Dock icon", isOn: $settings.showDockIcon)
                    .onChange(of: settings.showDockIcon) { _, newValue in
                        NSApplication.shared.setActivationPolicy(newValue ? .regular : .accessory)
                    }
            }
            GlobalHotkeySettingsSection(host: hotkeyHost)
            Section("Projects") {
                LabeledContent("Folder") {
                    HStack {
                        TextField("Folder", text: $projectsStore.folderInput)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                Task { await projectsStore.submitFolder() }
                            }
                        Button("Choose…") {
                            chooseFolder()
                        }
                    }
                }
                if let message = projectsStore.folderMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
            ProtectedBranchesEditor(settings: settings)
            BethCommandInstallSection()
            Section("Notifications") {
                Toggle("Notify when a task is assigned to me", isOn: $settings.notifyWhenTaskAssigned)
                Toggle("Notify about new Slack messages and mentions", isOn: $settings.notifyOnSlack)
                Toggle("MCP widget changes", isOn: $settings.notifyOnMcpWidgetChanges)
                Toggle("Show Slack message text in notifications", isOn: $settings.slackNotificationPreview)
                    .disabled(!settings.notifyOnSlack)
                QuietHoursSettings(settings: settings)
                HStack {
                    Button("Allow notifications") {
                        Task {
                            let granted = await NotificationService.shared.requestAuthorization()
                            notificationMessage = granted ? "Notifications allowed." : "Notifications are not allowed."
                        }
                    }
                    Button("Send test notification") {
                        Task {
                            let posted = await NotificationService.shared.postTestNotification()
                            notificationMessage = posted ? "Test notification sent." : "Could not send the notification."
                        }
                    }
                }
                if !notificationMessage.isEmpty {
                    Text(notificationMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            UninstallSection()
        }
        .formStyle(.grouped)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: projectsStore.folderPath)
        if panel.runModal() == .OK, let url = panel.url {
            Task { await projectsStore.setFolder(path: url.path) }
        }
    }
}
