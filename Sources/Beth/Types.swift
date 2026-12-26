import BethCore
import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    var selection: SidebarSection = .inbox {
        didSet {
            if selection != oldValue, let left = VoiceSection(rawValue: oldValue.rawValue) { filters.clear(left) }
        }
    }
    var filters = ViewFilters()
    var settingsTab: SettingsTab = .general
    var selectedProjectId: String?
    var selectedSessionId: String?
    var searchOpening: SessionSearchOpening?
    var selectedMeetingId: String?
    var selectedTaskId: String?
    var tasksScope: TaskScope = .all
    var taskFilter = TaskFilter()
    var selectedSlackId: String?
    var selectedInboxId: String?
    var selectedMcpToolId: String?
    var mcpSheet: McpSheetTarget?
    var selectedPluginId: String?
    var pluginRun: PluginRunnable?
    var pluginAction: PluginCommandPlan?
    var startTaskItem: WorkItem?
    var isStartTaskRunning = false
    var isPaletteVisible = false
    var paletteAfterDismiss: (@MainActor () -> Void)?
    var paletteSeed: PaletteSeed?
    var pendingVoiceCommand: String?
    var pendingVoiceControlUtterance: VoiceUtterance?
    var pendingAgentReply: PendingAgentReply?
    var agentReplySendRequest = 0
    var timerRequest: TimerRequest?
    var isVoiceHelpVisible = false
}

struct SessionSearchOpening: Equatable {
    let sessionId: String
    let messageIndex: Int
    let words: [String]
    let snippet: SearchSnippet?
}

struct PendingAgentReply: Identifiable, Equatable {
    let sessionId: String
    let paneId: String
    let agentTitle: String
    let detail: String
    let message: String

    var id: String { sessionId }
}

struct PaletteSeed: Equatable {
    var query: String
    var selectedId: String?
}

struct ApprovalActions {
    let approve: () -> Void
    let revoke: () -> Void
}

struct McpSheetTarget: Identifiable, Equatable {
    let serverId: UUID
    let toolName: String?

    var id: String { "\(serverId.uuidString)/\(toolName ?? "")" }
}

extension AppModel {
    func searchOpening(for sessionId: String) -> SessionSearchOpening? {
        searchOpening?.sessionId == sessionId ? searchOpening : nil
    }
}
