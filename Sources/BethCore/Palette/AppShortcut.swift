import Foundation

public enum AppShortcut: String, CaseIterable, Sendable {
    case commandPalette
    case toggleTerminal
    case newTerminalTab
    case closeTerminalTab
    case refreshTasks
    case focusProjectSearch
    case startTask
    case runMcpTool
    case nextConflict
    case previousConflict
    case voiceControl

    public var keys: String {
        switch self {
        case .commandPalette: "⌘K"
        case .toggleTerminal: "⌘J"
        case .newTerminalTab: "⌘T"
        case .closeTerminalTab: "⌘W"
        case .refreshTasks: "⌘R"
        case .focusProjectSearch: "⌘F"
        case .startTask: "S"
        case .runMcpTool: "⌘↵"
        case .nextConflict: "F7"
        case .previousConflict: "⇧F7"
        case .voiceControl: "⌃⌘V"
        }
    }

    public var title: String {
        switch self {
        case .commandPalette: "Open the command palette"
        case .toggleTerminal: "Show or hide the terminal"
        case .newTerminalTab: "Open a new terminal tab"
        case .closeTerminalTab: "Close the terminal tab"
        case .refreshTasks: "Refresh tasks"
        case .focusProjectSearch: "Search projects"
        case .startTask: "Start the selected task"
        case .runMcpTool: "Run the tool"
        case .nextConflict: "Next conflict"
        case .previousConflict: "Previous conflict"
        case .voiceControl: "Start or stop Voice Control"
        }
    }

    public var tooltip: String { "\(title) (\(keys))" }

    public var isInPalette: Bool {
        switch self {
        case .toggleTerminal, .newTerminalTab, .closeTerminalTab, .refreshTasks: true
        case .commandPalette, .focusProjectSearch, .startTask, .runMcpTool, .nextConflict, .previousConflict, .voiceControl: false
        }
    }
}
