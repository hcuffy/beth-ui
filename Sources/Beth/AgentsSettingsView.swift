import BethCore
import SwiftUI

struct AgentsSettingsView: View {
    @Bindable var settings: AppSettings
    let sessionsStore: SessionsStore
    let hooksManager: HooksManager
    @State private var pendingPreview: HooksPreview?

    var body: some View {
        Form {
            AgentsMonitoringSection(preferences: settings.preferences.agents, isHerdrInstalled: sessionsStore.isHerdrInstalled)
            AgentsAppsSection(preferences: settings.preferences.agents)
            Section("Claude Code hooks") {
                if hooksManager.entries.isEmpty {
                    Text("No Claude config folders found.")
                        .foregroundStyle(.secondary)
                }
                ForEach(hooksManager.entries) { entry in
                    row(for: entry)
                }
                if let message = hooksManager.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
                Text("Without hooks, an agent's status comes from herdr and process detection, which can lag or guess.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Notifications") {
                Toggle("Notify when an agent needs me", isOn: $settings.notifyWhenAgentNeedsMe)
            }
        }
        .formStyle(.grouped)
        .onAppear { hooksManager.refresh(configs: sessionsStore.configs) }
        .sheet(item: $pendingPreview) { preview in
            HooksInstallSheet(
                preview: preview,
                onCancel: { pendingPreview = nil },
                onConfirm: {
                    hooksManager.apply(preview)
                    pendingPreview = nil
                }
            )
        }
    }

    private func row(for entry: HooksEntry) -> some View {
        LabeledContent {
            HStack {
                Button("Install…") { pendingPreview = hooksManager.preview(.install, for: entry.config) }
                    .disabled(entry.state == .installed || isUnreadable(entry.state))
                Button("Remove…") { pendingPreview = hooksManager.preview(.remove, for: entry.config) }
                    .disabled(entry.state == .notInstalled || isUnreadable(entry.state))
            }
        } label: {
            VStack(alignment: .leading) {
                Text(entry.config.label)
                Text(stateText(entry.state))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func isUnreadable(_ state: HookInstallState) -> Bool {
        if case .unreadable = state { return true }
        return false
    }

    private func stateText(_ state: HookInstallState) -> String {
        switch state {
        case .notInstalled: "Not installed"
        case .installed: "Installed"
        case .partial: "Partly installed"
        case .unreadable(let reason): "settings.json unreadable: \(reason)"
        }
    }
}
