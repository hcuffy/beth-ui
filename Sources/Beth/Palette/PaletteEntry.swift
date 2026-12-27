import BethCore
import Foundation

struct PaletteEntry {
    let item: PaletteItem
    let run: @MainActor () -> Void
}

@MainActor
struct PaletteContext {
    let appModel: AppModel
    let opener: TerminalOpener
    let settings: AppSettings
    let projectsStore: ProjectsStore
    let coordinator: AgentCoordinator
    let tasksCoordinator: TasksCoordinator
    let mcpStore: McpServersStore
    let mcpWidgets: McpWidgetsStore
    let pluginsStore: PluginsStore
    let connectionStatus: ConnectionStatus
    let focus: FocusCoordinator
    let inbox: InboxContext
    let insightStore: InsightStore
    let openSettings: () -> Void

    var reveal: @MainActor () -> Void = {}

    func revealing(with reveal: @escaping @MainActor () -> Void) -> PaletteContext {
        var copy = self
        copy.reveal = reveal
        return copy
    }

    var services: ConnectedServices { connectionStatus.services }

    var askDirectory: String { opener.askDirectory }
}

struct PendingAsk: Equatable {
    let prompt: String
    let directory: String
}
