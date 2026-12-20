import Foundation

public struct PaletteQuickActionState: Equatable, Sendable {
    public var hasSlack: Bool
    public var isFocusActive: Bool
    public var isMuted: Bool
    public var isInsightsEnabled: Bool

    public init(hasSlack: Bool, isFocusActive: Bool, isMuted: Bool, isInsightsEnabled: Bool) {
        self.hasSlack = hasSlack
        self.isFocusActive = isFocusActive
        self.isMuted = isMuted
        self.isInsightsEnabled = isInsightsEnabled
    }
}

public struct PaletteQuickAction: Equatable, Sendable {
    public enum Kind: Sendable {
        case toggleFocus
        case mute
        case unmute
        case scanInsights
    }

    public let kind: Kind
    public let id: String
    public let title: String
    public let keywords: [String]
}

public enum PaletteQuickActions {
    public static func actions(for state: PaletteQuickActionState) -> [PaletteQuickAction] {
        var result: [PaletteQuickAction] = []
        if state.hasSlack || state.isFocusActive {
            result.append(
                PaletteQuickAction(
                    kind: .toggleFocus, id: "toggle-focus", title: "Toggle Focus auto-reply", keywords: ["focus", "slack", "reply", "away"]))
        }
        if state.isMuted {
            result.append(PaletteQuickAction(kind: .unmute, id: "unmute", title: "Unmute notifications", keywords: ["quiet", "sound"]))
        } else {
            result.append(
                PaletteQuickAction(kind: .mute, id: "mute", title: "Mute notifications for 1 hour", keywords: ["quiet", "silence", "do not disturb"]))
        }
        if state.isInsightsEnabled {
            result.append(
                PaletteQuickAction(
                    kind: .scanInsights, id: "scan-insights", title: "Scan Insights", keywords: ["suggestions", "workflow", "refresh"]))
        }
        return result
    }
}
