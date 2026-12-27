public enum VoiceWindowPolicy {
    private static let backgroundItems: Set<String> = [
        "action:mute", "action:unmute", "action:refresh-tasks", "action:scan-insights", "action:dock-icon", "action:toggle-focus",
        "action:close-tab",
    ]

    private static let backgroundPrefixes = ["mcp-widget:", "mcp-connect:"]

    public static func needsWindow(for action: VoiceAction) -> Bool {
        switch action {
        case .setFocus, .setVacation, .startTimer, .stopTimer, .addTask, .confirm, .cancel, .undo, .stopListening: false
        default: true
        }
    }

    public static func needsWindow(forItemId id: String) -> Bool {
        guard let risk = PaletteVoicePolicy.risk(forItemId: id), risk != .screenOnly else { return false }
        return !backgroundItems.contains(id) && !backgroundPrefixes.contains { id.hasPrefix($0) }
    }
}
