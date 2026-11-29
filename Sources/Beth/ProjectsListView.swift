import BethCore
import SwiftUI

struct ProjectsListView: View {
    @Bindable var projectsStore: ProjectsStore
    @Bindable var appModel: AppModel
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchField
            content
        }
        .navigationTitle("Projects")
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await projectsStore.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(projectsStore.isScanning)
                .help("Rescan the projects folder")
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search projects", text: $projectsStore.searchText)
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
            Button("Focus search") {
                isSearchFocused = true
            }
            .keyboardShortcut("f", modifiers: .command)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .padding(8)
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
                Button("Open Settings") { appModel.selection = .settings }
            }
        } else if projectsStore.repositories.isEmpty {
            ContentUnavailableView(
                "No repositories",
                systemImage: "folder",
                description: Text("No folder with a .git entry was found directly inside \(projectsStore.folderPath).")
            )
        } else if repositories.isEmpty {
            ContentUnavailableView.search(text: projectsStore.searchText)
        } else {
            List(repositories, selection: $appModel.selectedProjectId) { repository in
                ProjectRowView(repository: repository) {
                    Task { await projectsStore.approve(path: repository.path) }
                }
                .tag(repository.path)
            }
        }
    }
}
