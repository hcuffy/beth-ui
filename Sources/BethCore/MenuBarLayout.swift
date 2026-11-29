import Foundation

public enum MenuBarBlock: Hashable, Sendable {
    case agentSummary
    case waiting
    case inbox
    case tasks
    case nextMeeting
    case today
    case timer
    case slack
    case mcpWidgets
}

public enum MenuBarLayout {
    private static let order: [MenuBarBlock] = [.agentSummary, .waiting, .inbox, .tasks, .nextMeeting, .today, .timer, .slack, .mcpWidgets]

    public static func blocks(for services: ConnectedServices) -> [MenuBarBlock] {
        order.filter { isVisible($0, with: services) }
    }

    private static func isVisible(_ block: MenuBarBlock, with services: ConnectedServices) -> Bool {
        switch block {
        case .agentSummary, .waiting, .inbox, .mcpWidgets: true
        case .tasks: services.hasTaskSource
        case .nextMeeting, .today: services.hasCalendar
        case .timer: services.hasTMetric
        case .slack: services.hasSlack
        }
    }
}
