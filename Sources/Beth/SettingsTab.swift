import Foundation

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case accounts
    case agents
    case models
    case calendar
    case voice
    case grokBot
    case insights

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .accounts: "Accounts"
        case .agents: "Agents"
        case .models: "Models"
        case .calendar: "Calendar"
        case .voice: "Voice"
        case .grokBot: "Grok Bot"
        case .insights: "Insights"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .accounts: "key"
        case .agents: "sparkles"
        case .models: "cpu"
        case .calendar: "calendar"
        case .voice: "mic"
        case .grokBot: "antenna.radiowaves.left.and.right"
        case .insights: "lightbulb"
        }
    }
}
