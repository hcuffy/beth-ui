import BethCore
import SwiftUI

struct ProjectsListView: View {
    @Bindable var projectsStore: ProjectsStore
    let ignoredProjects: IgnoredProjectSettings
    @Bindable var appModel: AppModel
    @State private var isIgnoredExpanded = false

    var body: some View {
        content
            .navigationTitle("Projects")
            .searchable(text: $projectsStore.searchText, placement: .toolbar, prompt: "Search projects")
            .toolbar {
                ToolbarItem {
                    HStack(spacing: 8) {
                        if projectsStore.isScanning && !projectsStore.repositories.isEmpty {
                            ProgressView()
                                .controlSize(.small)
                                .accessibilityLabel("Scanning projects")
                        }
                        Button {
                            Task { await projectsStore.refresh() }
                        } label: {
                            Label("Refresh", systemImage: "arrow.clockwise")
                        }
                        .disabled(projectsStore.isScanning)
                        .tooltip("Rescan the projects folder")
                    }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let repositories = projectsStore.filteredRepositories
        if projectsStore.isScanning && projectsStore.repositories.isEmpty {
            ProgressView("Scanning projects")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !projectsStore.folderExists {
            ContentUnavailableView {
                Label("Projects folder not found", systemImage: "folder.badge.questionmark")
            } description: {
                Text("\(projectsStore.folderPath) does not exist. Choose another folder in Settings.")
            } actions: {
                Button("Open Settings") {
                    ActivationPolicy.bringToFront()
                    appModel.settingsTab = .workspace
                    appModel.selection = .settings
                }
            }
        } else if projectsStore.repositories.isEmpty {
            ContentUnavailableView {
                Label("No repositories", systemImage: "folder")
            } description: {
                Text(emptyDescription)
            } actions: {
                Button("Choose folder…") { ProjectFolderPicker.chooseFolder(for: projectsStore) }
                    .tooltip("Pick a different projects folder")
                if projectsStore.canScanDeeper {
                    Button("Look deeper") { Task { await projectsStore.scanDeeper() } }
                        .tooltip("Also look one folder level further down")
                }
            }
        } else if repositories.isEmpty {
            ContentUnavailableView.search(text: projectsStore.searchText)
        } else {
            list(ignoredProjects.split(repositories))
        }
    }

    private var emptyDescription: String {
        let depth = projectsStore.scanDepth
        let levels = depth == 1 ? "directly inside" : "within \(depth) folder levels of"
        return "No folder with a .git entry was found \(levels) \(projectsStore.folderPath)."
    }

    private func list(_ split: ProjectSplit) -> some View {
        List(selection: $appModel.selectedProjectId) {
            ForEach(split.counted) { row($0) }
            if !split.ignored.isEmpty {
                Section {
                    if showsIgnored {
                        ForEach(split.ignored) { row($0) }
                    }
                } header: {
                    ignoredHeader(count: split.ignored.count)
                }
            }
        }
    }

    private var showsIgnored: Bool {
        isIgnoredExpanded || !projectsStore.searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func ignoredHeader(count: Int) -> some View {
        Button {
            isIgnoredExpanded.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: showsIgnored ? "chevron.down" : "chevron.right")
                    .frame(width: 12)
                Text("Ignored (\(count))")
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .tooltip("Show or hide ignored projects")
        .accessibilityValue(showsIgnored ? "Expanded" : "Collapsed")
    }

    private func row(_ repository: GitRepository) -> some View {
        ProjectRowView(
            repository: repository, ignoredProjects: ignoredProjects, parentLabel: projectsStore.parentLabels[repository.path],
            review: ApprovalReview(projectsStore: projectsStore, path: repository.path)
        )
        .tag(repository.path)
    }
}
