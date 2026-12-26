import AppKit
import BethCore

@MainActor
enum VoiceTyping {
    static func type(_ text: String, isBlocked: Bool, wasActive: Bool = true) -> String? {
        let isAppActive = wasActive && NSApplication.shared.isActive
        let surface = VoiceTypingSurface(focus: VoiceTextTarget.focus(), isAppActive: isAppActive, isBlocked: isBlocked)
        if let refusal = VoiceTypingPolicy.refusal(for: surface) { return refusal }
        let cleaned = ControlCharacterSanitizer.singleLine(text)
        return VoiceTextTarget.current()?.insert(cleaned) == true ? nil : "Beth could not type there."
    }
}
