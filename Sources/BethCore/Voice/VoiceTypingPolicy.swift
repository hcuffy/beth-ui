public enum VoiceTypingFocus: Equatable, Sendable {
    case textField
    case secureField
    case terminal
    case nothing
}

public struct VoiceTypingSurface: Equatable, Sendable {
    public var focus: VoiceTypingFocus
    public var isAppActive: Bool
    public var isBlocked: Bool

    public init(focus: VoiceTypingFocus, isAppActive: Bool, isBlocked: Bool) {
        self.focus = focus
        self.isAppActive = isAppActive
        self.isBlocked = isBlocked
    }
}

public enum VoiceTypingPolicy {
    public static let terminalRefusal = "Voice typing is blocked in the terminal."

    public static func refusal(for surface: VoiceTypingSurface) -> String? {
        if surface.focus == .terminal { return terminalRefusal }
        if !surface.isAppActive { return "Beth is not in front." }
        if surface.isBlocked { return "Close the dialog or confirmation first." }
        switch surface.focus {
        case .textField: return nil
        case .secureField: return "Voice typing is blocked in password fields."
        case .terminal, .nothing: return "Click into a Beth text field first."
        }
    }
}
