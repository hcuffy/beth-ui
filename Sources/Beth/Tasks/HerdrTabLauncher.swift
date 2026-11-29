import BethCore
import Foundation

@MainActor
enum HerdrTabLauncher {
    static func open(_ launch: StartTaskLaunch, title: String, opener: TerminalOpener) async {
        guard let executable = HerdrClient.locate() else {
            fallBack(launch, opener: opener, reason: "herdr was not found")
            return
        }
        let client = HerdrClient(executable: executable, runner: ProcessCommandRunner(timeout: 5))
        let tab = HerdrClaudeTab(
            directory: launch.directory, label: title, modelId: launch.modelId, prompt: launch.prompt,
            promptDirectory: BethSupportPaths().directory + "/start-prompts")
        do {
            try await client.openClaudeTab(tab)
        } catch {
            fallBack(launch, opener: opener, reason: error.message)
        }
    }

    private static func fallBack(_ launch: StartTaskLaunch, opener: TerminalOpener, reason: String) {
        opener.openClaude(in: launch.directory, modelId: launch.modelId, prompt: launch.prompt)
        opener.terminalStore.launchErrorMessage = "Could not open a herdr tab (\(reason)). Claude was opened in Beth's terminal instead."
    }
}
