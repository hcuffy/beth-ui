import BethCore
import SwiftUI

struct WorkspaceSettingsView: View {
    @Bindable var settings: AppSettings
    @Bindable var projectsStore: ProjectsStore

    var body: some View {
        Form {
            TerminalSettingsSection(display: settings.preferences.display)
            ProjectsSettingsSection(projectsStore: projectsStore)
            WorkspaceEditorSection(preferences: settings.preferences.agents)
            ProtectedBranchesEditor(settings: settings)
        }
        .formStyle(.grouped)
    }
}

struct WorkspaceEditorSection: View {
    @Bindable var preferences: AgentPreferences

    var body: some View {
        Section("Editor") {
            AppChoicePickerRow(
                title: "Open in…", candidates: KnownApps.editors, noneFoundText: "Automatic (none found)", choice: $preferences.editorChoice)
            Text("Used by the project action that opens a folder in your editor.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
