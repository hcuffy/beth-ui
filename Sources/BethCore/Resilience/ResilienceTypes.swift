public enum FeatureId: String, Codable, Hashable, CaseIterable, Sendable {
    case slack, tasks, tmetric, calendar, mcpServers, mcpWidgets, connector, helper, sessions, projects
    case focus, vacation, insights, updates, voice, voiceControl, hotkey, terminal, plugins

    public var title: String {
        switch self {
        case .slack: "Slack"
        case .tasks: "Tasks"
        case .tmetric: "TMetric"
        case .calendar: "Calendar"
        case .mcpServers: "MCP servers"
        case .mcpWidgets: "MCP widgets"
        case .connector: "Remote connector"
        case .helper: "Helper"
        case .sessions: "Claude Code sessions"
        case .projects: "Projects"
        case .focus: "Focus"
        case .vacation: "Vacation Mode"
        case .insights: "Insights"
        case .updates: "Updates"
        case .voice: "Voice"
        case .voiceControl: "Voice Control"
        case .hotkey: "Global hotkey"
        case .terminal: "Terminal"
        case .plugins: "Plugins"
        }
    }
}

public enum FailureKind: Equatable, Sendable {
    case transient
    case rateLimited(seconds: Int?)
    case permanent
}

public protocol ClassifiedError: Error {
    var failureKind: FailureKind { get }
    var message: String { get }
}

public struct OperationSkipped: Error, Equatable, Sendable {
    public init() {}
}
