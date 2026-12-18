import Foundation
import Observation

public enum AlertArea: String, CaseIterable, Sendable {
    case inbox
    case agents
    case tasks
    case slack
    case calendar
    case mcp

    public var title: String {
        switch self {
        case .inbox: "Inbox"
        case .agents: "Agents"
        case .tasks: "Tasks"
        case .slack: "Slack"
        case .calendar: "Calendar"
        case .mcp: "MCP"
        }
    }

    public init?(block: MenuBarBlock) {
        switch block {
        case .agentSummary, .waiting: self = .agents
        case .inbox: self = .inbox
        case .tasks: self = .tasks
        case .nextMeeting, .today: self = .calendar
        case .slack: self = .slack
        case .mcpWidgets: self = .mcp
        case .timer: return nil
        }
    }

    public init(content: InboxContent) {
        switch content {
        case .agent: self = .agents
        case .workItem: self = .tasks
        case .slack, .focusPending: self = .slack
        case .localTask: self = .inbox
        }
    }
}

public enum AlertLevel: String, CaseIterable, Sendable {
    case on
    case silent
    case hidden

    public var title: String {
        switch self {
        case .on: "On"
        case .silent: "Silent: no notifications"
        case .hidden: "Dead silent: no notifications or counts"
        }
    }
}

@MainActor
@Observable
public final class SectionAlertSettings {
    private static let levelsKey = "sectionAlertLevels"

    @ObservationIgnored private let userDefaults: UserDefaults
    private var levels: [AlertArea: AlertLevel]

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let stored = userDefaults.dictionary(forKey: Self.levelsKey) as? [String: String] ?? [:]
        var levels: [AlertArea: AlertLevel] = [:]
        for (key, value) in stored {
            if let area = AlertArea(rawValue: key), let level = AlertLevel(rawValue: value) { levels[area] = level }
        }
        self.levels = levels
    }

    public func level(for area: AlertArea) -> AlertLevel {
        levels[area] ?? .on
    }

    public func setLevel(_ level: AlertLevel, for area: AlertArea) {
        levels[area] = level
        save()
    }

    public func setAll(_ level: AlertLevel) {
        for area in AlertArea.allCases { levels[area] = level }
        save()
    }

    public func allowsNotifications(from area: AlertArea) -> Bool {
        level(for: area) == .on
    }

    public func isShown(_ area: AlertArea?) -> Bool {
        guard let area else { return true }
        return level(for: area) != .hidden
    }

    public func counted(_ entries: [InboxEntry]) -> [InboxEntry] {
        guard isShown(.inbox) else { return [] }
        return entries.filter { isShown(AlertArea(content: $0.content)) }
    }

    private func save() {
        let stored = Dictionary(uniqueKeysWithValues: levels.map { ($0.key.rawValue, $0.value.rawValue) })
        userDefaults.set(stored, forKey: Self.levelsKey)
    }
}
