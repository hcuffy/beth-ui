import BethCore
import Foundation

@MainActor
struct McpRunnerServices {
    let store: McpServersStore
    let widgets: McpWidgetsStore
    let opener: TerminalOpener
    let settings: AppSettings
    let appModel: AppModel

    var askDirectory: String { opener.askDirectory }
    var modelId: String? { settings.modelId(for: .session) }

    func sendToClaude(_ pending: PendingAsk) {
        opener.openClaudeInPlanMode(in: pending.directory, modelId: modelId, prompt: pending.prompt)
    }

    func openInSection(_ target: McpSheetTarget) {
        appModel.selection = .mcp
        if let toolName = target.toolName {
            appModel.selectedMcpToolId = McpServersStore.resultKey(serverId: target.serverId, toolName: toolName)
        }
    }
}
