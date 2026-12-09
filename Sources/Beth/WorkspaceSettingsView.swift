import BethCore
import SwiftUI

struct WorkspaceSettingsView: View {
    @Bindable var settings: AppSettings
    @Bindable var projectsStore: ProjectsStore

    var body: some View {
        Form {
            TerminalSettingsSection(display: settings.preferences.display)
            ProjectsSettingsSection(projectsStore: projectsStore)
            ProtectedBranchesEditor(settings: settings)
        }
        .formStyle(.grouped)
    }
}
