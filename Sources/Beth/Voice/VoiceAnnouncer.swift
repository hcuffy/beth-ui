import AppKit
import BethCore

@MainActor
enum VoiceAnnouncer {
    static func announce(_ phase: VoicePhase) {
        guard let text = phase.spokenAnnouncement else { return }
        announce(text)
    }

    static func announce(_ text: String) {
        NSAccessibility.post(
            element: NSApplication.shared, notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
