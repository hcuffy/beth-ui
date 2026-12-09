import AppKit
import BethCore

@MainActor
enum ProjectFolderPicker {
    static func chooseFolder(for projectsStore: ProjectsStore) {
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
