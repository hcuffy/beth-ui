import Foundation

public enum VoiceReleaseRoute: Equatable, Sendable {
    case type(String)
    case runCommand(String)
    case review
}

public enum VoiceRelease {
    public static func route(_ transcript: String, hasTextTarget: Bool, action: VoiceReleaseAction) -> VoiceReleaseRoute {
        let cleaned = ControlCharacterSanitizer.singleLine(transcript).trimmingCharacters(in: .whitespacesAndNewlines)
        if hasTextTarget, !cleaned.isEmpty { return .type(cleaned) }
        return action == .runCommands ? .runCommand(transcript) : .review
    }
}
