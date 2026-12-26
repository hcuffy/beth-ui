import AppKit
import BethCore

@MainActor
enum VoiceTyping {
    static func type(_ text: String, isBlocked: Bool) -> String? {
        let surface = VoiceTypingSurface(focus: VoiceTextTarget.focus(), isAppActive: NSApplication.shared.isActive, isBlocked: isBlocked)
        if let refusal = VoiceTypingPolicy.refusal(for: surface) { return refusal }
        let cleaned = ControlCharacterSanitizer.singleLine(text)
        return VoiceTextTarget.current()?.insert(cleaned) == true ? nil : "Beth could not type there."
    }
}
