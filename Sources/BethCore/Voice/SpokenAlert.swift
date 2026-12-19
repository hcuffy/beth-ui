import Foundation

public enum SpokenAlert {
    public static let titleLimit = 40

    public static func phrase(for event: AttentionEvent) -> String {
        let title = String(ControlCharacterSanitizer.singleLine(event.title).prefix(titleLimit))
        let subject = title.isEmpty ? "An agent" : "\(title) agent"
        return event.status == .needsPermission ? "\(subject) needs permission" : "\(subject) is waiting"
    }

    public static func shouldSpeak(isEnabled: Bool, quietHours: QuietHours, now: Date) -> Bool {
        isEnabled && !quietHours.isQuiet(at: now)
    }

    public static func shouldSpeakFocusReminder(isEnabled: Bool, quietHours: QuietHours, now: Date) -> Bool {
        isEnabled && !quietHours.isQuiet(at: now)
    }
}
