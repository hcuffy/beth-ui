import BethCore
import SwiftUI

struct AgentsMonitoringSection: View {
    @Bindable var preferences: AgentPreferences
    let isHerdrInstalled: Bool

    var body: some View {
        Section("Monitoring") {
            Toggle("Watch for running Claude Code sessions", isOn: $preferences.watchesSessions)
                .tooltip("Checks the running processes every few seconds to see which sessions are open.")
            Toggle("Use herdr when installed", isOn: herdrBinding)
                .disabled(!isHerdrInstalled || !preferences.watchesSessions)
                .tooltip("Reads agent status from herdr and lets you jump to its panes.")
            if !isHerdrInstalled {
                Text("herdr was not found. Install it and restart Beth to use it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if !preferences.watchesSessions {
                Text("Monitoring is off. Hooks still report status. Saved sessions stay as they are.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var herdrBinding: Binding<Bool> {
        Binding(
            get: { preferences.usesHerdr(isInstalled: isHerdrInstalled) },
            set: { preferences.setUsesHerdr($0) }
        )
    }
}

struct AgentsAppsSection: View {
    @Bindable var preferences: AgentPreferences

    var body: some View {
        Section("Apps") {
            AppChoicePickerRow(
                title: "Terminal app", candidates: KnownApps.terminals, noneFoundText: "Automatic (none found)", choice: $preferences.terminalChoice)
            Text("Used to bring your terminal forward when you jump to an agent's pane.")
                .font(.callout)
                .foregroundStyle(.secondary)
            AppChoicePickerRow(
                title: "Open in…", candidates: KnownApps.editors, noneFoundText: "Automatic (none found)", choice: $preferences.editorChoice)
            Text("Used by the project action that opens a folder in your editor.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
