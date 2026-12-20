import BethCore
import Foundation

enum SidebarSection: String, CaseIterable, Identifiable {
    case agents
    case inbox
    case projects
    case tasks
    case calendar
    case slack
    case time
    case mcp
    case plugins
    case insights
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .tasks: "Tasks"
        case .agents: "Agents"
        case .projects: "Projects"
        case .plugins: "Plugins"
        case .calendar: "Calendar"
        case .slack: "Slack"
        case .time: "Time"
        case .mcp: "MCP"
        case .insights: "Insights"
        case .settings: "Settings"
        }
    }

    var symbolName: String {
        switch self {
        case .inbox: "tray"
        case .tasks: "checklist"
        case .agents: "sparkles"
        case .projects: "folder"
        case .plugins: "puzzlepiece"
        case .calendar: "calendar"
        case .slack: "bubble.left.and.bubble.right"
        case .time: "timer"
        case .mcp: "puzzlepiece.extension"
        case .insights: "lightbulb"
        case .settings: "gearshape"
        }
    }

    var shortcutKey: Character {
        switch self {
        case .agents: "1"
        case .inbox: "2"
        case .projects: "3"
        case .tasks: "4"
        case .calendar: "5"
        case .slack: "6"
        case .time: "7"
        case .mcp: "8"
        case .plugins: "9"
        case .insights: "0"
        case .settings: ","
        }
    }

    var usesSinglePane: Bool {
        switch self {
        case .time, .insights: true
        case .agents, .inbox, .projects, .tasks, .calendar, .slack, .mcp, .plugins, .settings: false
        }
    }

    var emptyTitle: String {
        switch self {
        case .inbox: "All clear"
        default: "Nothing here yet"
        }
    }

    var summary: String {
        switch self {
        case .inbox: "Everything that needs you"
        case .tasks: "Issues, reviews and pull requests"
        case .agents: "Claude Code sessions"
        case .projects: "Git repositories"
        case .plugins: "Claude Code plugins and skills"
        case .calendar: "Today's and tomorrow's meetings"
        case .slack: "Unread messages and mentions"
        case .time: "Your timer"
        case .mcp: "MCP servers and tools"
        case .insights: "Suggestions from your work"
        case .settings: "Accounts and preferences"
        }
    }

    var emptyDescription: String {
        switch self {
        case .inbox: "Anything that needs you, from agents, tasks and messages, will show up here."
        case .tasks: "Your assigned GitHub, GitLab and Linear issues, review requests and pull or merge requests will appear here, ready to start."
        case .agents: "Running Claude Code sessions and whether they work or wait for you will appear here."
        case .projects: "Git repositories in your projects folder, with branches and their state, will appear here."
        case .plugins: "Claude Code plugins and skills installed on this Mac, with what they contain, will appear here."
        case .calendar: "Today's and tomorrow's meetings from your calendars will appear here."
        case .slack: "Unread direct messages and mentions will appear here."
        case .time: "Your running timer will appear here."
        case .mcp: "MCP servers you add or import, with their tools and status, will appear here."
        case .insights: "Suggestions from your skills, AI sessions, git history and installed apps will appear here after a scan."
        case .settings: "Accounts, agents, models and the rest of Beth's settings."
        }
    }

    func isVisible(with services: ConnectedServices) -> Bool {
        switch self {
        case .agents, .inbox, .projects, .plugins, .settings: true
        case .tasks: services.hasTaskSource
        case .calendar: services.hasCalendar
        case .slack: services.hasSlack
        case .time: services.hasTMetric
        case .mcp: services.hasMcpServers
        case .insights: services.isInsightsEnabled
        }
    }

    static func visible(with services: ConnectedServices) -> [SidebarSection] {
        allCases.filter { $0.isVisible(with: services) }
    }
}
