import BethCore
import Foundation

@MainActor
struct TerminalOpener {
    let appModel: AppModel
    let projectsStore: ProjectsStore
    let terminalStore: TerminalSessionStore

    var defaultDirectory: String {
        appModel.selectedProjectId ?? projectsStore.folderPath
    }

    var askDirectory: String {
        AskDirectory.resolve(
            AskDirectoryCandidates(
                selectedTabDirectory: terminalStore.selectedTab?.workingDirectory,
                selectedProjectPath: appModel.selectedProjectId,
                projectsFolder: projectsStore.folderPath,
                homeDirectory: NSHomeDirectory()))
    }

    func openNewTab() {
        open(in: defaultDirectory)
    }

    func open(in directory: String) {
        terminalStore.openTab(TerminalTabRequest(workingDirectory: directory))
    }

    func openClaude(in directory: String, modelId: String?) {
        openTab(in: directory) { () throws(TerminalLaunchError) in try TerminalLaunch.claude(modelId: modelId) }
    }

    func openClaude(in directory: String, modelId: String?, prompt: String) {
        openTab(in: directory) { () throws(TerminalLaunchError) in try TerminalLaunch.claude(modelId: modelId, prompt: prompt) }
    }

    func openClaudeInPlanMode(in directory: String, modelId: String?, prompt: String) {
        openTab(in: directory) { () throws(TerminalLaunchError) in try TerminalLaunch.claude(modelId: modelId, prompt: prompt, isPlanMode: true) }
    }

    private func openTab(in directory: String, command build: () throws(TerminalLaunchError) -> TerminalLaunchCommand) {
        do {
            let command = try build()
            terminalStore.launchErrorMessage = nil
            terminalStore.openTab(TerminalTabRequest(workingDirectory: directory, launchCommand: command))
        } catch {
            terminalStore.launchErrorMessage = error.message
        }
    }
}
