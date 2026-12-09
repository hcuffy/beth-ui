import Foundation

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case workspace
    case notifications
    case accounts
    case tasks
    case agents
    case models
    case calendar
    case voice
    case remoteConnector
    case insights

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .workspace: "Workspace"
        case .notifications: "Notifications"
        case .accounts: "Accounts"
        case .tasks: "Tasks"
        case .agents: "Agents"
        case .models: "Models"
        case .calendar: "Calendar"
        case .voice: "Voice"
        case .remoteConnector: "Remote connector"
        case .insights: "Insights"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .workspace: "folder"
        case .notifications: "bell"
        case .accounts: "key"
        case .tasks: "checklist"
        case .agents: "sparkles"
        case .models: "cpu"
        case .calendar: "calendar"
        case .voice: "mic"
        case .remoteConnector: "antenna.radiowaves.left.and.right"
        case .insights: "lightbulb"
        }
    }
}
