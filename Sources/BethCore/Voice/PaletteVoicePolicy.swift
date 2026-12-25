import Foundation

public enum PaletteVoicePolicy {
    public static let toggleFocusId = "action:toggle-focus"

    private static let exact: [String: VoiceActionRisk] = [
        "action:new-tab": .immediate,
        "action:toggle-terminal": .undoable,
        "action:close-tab": .confirm,
        "action:jump-waiting": .immediate,
        "action:refresh-tasks": .immediate,
        "action:voice": .screenOnly,
        "action:toggle-focus": .confirm,
        "action:mute": .undoable,
        "action:unmute": .undoable,
        "action:scan-insights": .immediate,
        "action:dock-icon": .confirm,
        "timer:start": .immediate,
        "timer:stop": .immediate,
        "ask": .screenOnly,
    ]

    private static let prefixes: [String: VoiceActionRisk] = [
        "go:": .immediate,
        "agent:": .immediate,
        "task-open:": .immediate,
        "task-start:": .immediate,
        "project-terminal:": .immediate,
        "project-claude:": .confirm,
        "mcp:": .immediate,
        "mcp-login:": .immediate,
        "mcp-connect:": .immediate,
        "mcp-widget:": .immediate,
        "plugin:": .immediate,
    ]

    public static func risk(forItemId id: String) -> VoiceActionRisk? {
        if let risk = exact[id] { return risk }
        return prefixes.first { id.hasPrefix($0.key) }?.value
    }

    public static func effect(forItemTitle title: String) -> String {
        "Run \"\(title)\"."
    }
}
