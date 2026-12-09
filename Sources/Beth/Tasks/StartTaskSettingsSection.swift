import BethCore
import SwiftUI

struct StartTaskSettingsSection: View {
    @Bindable var settings: AppSettings
    let projectsStore: ProjectsStore

    var body: some View {
        Section("Start task") {
            Toggle("Create a worktree instead of switching the branch", isOn: $settings.startTaskUsesWorktree)
            Toggle("Open Claude in a herdr tab instead of Beth's terminal", isOn: $settings.startTaskOpensHerdrTab)
            TextField("Label to add on GitHub and GitLab", text: $settings.startTaskLabel, prompt: Text("Empty means no change"))
                .textFieldStyle(.roundedBorder)
            TextField(
                "Linear state for started issues", text: $settings.startTaskLinearStateName, prompt: Text("Empty means the first started state")
            )
            .textFieldStyle(.roundedBorder)
            BranchNameTemplateField(git: settings.preferences.git)
            Text(
                "The label is added when you start a GitHub or GitLab issue. Linear issues are moved to the state named above, or to the first started state."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            LinearTeamRepositoriesEditor(settings: settings, projectsStore: projectsStore)
            if !settings.dismissedTaskSourceHints.isEmpty {
                Button("Show hidden setup hints in Tasks again") {
                    settings.dismissedTaskSourceHints = []
                }
            }
        }
    }
}

struct LinearTeamRepositoriesEditor: View {
    @Bindable var settings: AppSettings
    let projectsStore: ProjectsStore
    @State private var teamKey = ""
    @State private var repositoryPath: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Linear team to repository")
                .font(.subheadline.weight(.semibold))
            if settings.linearTeamRepositories.isEmpty {
                Text("No mappings yet. A Linear issue needs one to suggest a repository.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(settings.linearTeamRepositories.keys.sorted(), id: \.self) { key in
                mappingRow(key)
            }
            HStack {
                TextField("Team key", text: $teamKey)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                Picker("Repository", selection: $repositoryPath) {
                    Text("Choose").tag(String?.none)
                    ForEach(projectsStore.repositories) { repository in
                        Text(verbatim: repository.name).tag(Optional(repository.path))
                    }
                }
                .labelsHidden()
                Button("Add", action: add)
                    .disabled(LinearTeamMapping.normalizedKey(teamKey) == nil || repositoryPath == nil)
            }
        }
    }

    private func mappingRow(_ key: String) -> some View {
        HStack {
            Text(verbatim: key)
                .font(.callout.monospaced())
            Image(systemName: "arrow.right")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(verbatim: repositoryName(for: settings.linearTeamRepositories[key] ?? ""))
                .lineLimit(1)
            Spacer()
            Button {
                settings.linearTeamRepositories[key] = nil
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Remove mapping for \(key)")
        }
    }

    private func repositoryName(for path: String) -> String {
        projectsStore.repositories.first { $0.path == path }?.name ?? URL(fileURLWithPath: path).lastPathComponent
    }

    private func add() {
        guard let key = LinearTeamMapping.normalizedKey(teamKey), let repositoryPath else { return }
        settings.linearTeamRepositories[key] = repositoryPath
        teamKey = ""
        self.repositoryPath = nil
    }
}
