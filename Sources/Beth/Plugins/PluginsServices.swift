import BethCore
import Foundation

@MainActor
struct PluginsServices {
    let store: PluginsStore
    let opener: TerminalOpener
    let settings: AppSettings
    let appModel: AppModel

    var modelId: String? { settings.modelId(for: .session) }

    var defaultDirectory: String {
        AskDirectory.resolve(
            AskDirectoryCandidates(
                selectedTabDirectory: nil, selectedProjectPath: appModel.selectedProjectId, projectsFolder: opener.projectsStore.folderPath,
                homeDirectory: NSHomeDirectory()))
    }

    var directoryChoices: [String] {
        var choices = [defaultDirectory]
        for path in opener.projectsStore.repositories.map(\.path) + [NSHomeDirectory()] where !choices.contains(path) { choices.append(path) }
        return choices
    }

    func run(_ input: PluginRunInput) -> String? {
        do {
            let request = try PluginRun.tabRequest(input, knownConfigs: store.configs)
            opener.terminalStore.launchErrorMessage = nil
            opener.terminalStore.openTab(request)
            return nil
        } catch {
            return error.message
        }
    }

    func configLabel(for path: String) -> String {
        store.configs.first { $0.path == path }?.label ?? path
    }
}
