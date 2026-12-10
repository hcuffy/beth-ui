import Foundation

public enum TimerRequest: String, Equatable, Sendable, Identifiable {
    case start
    case stop

    public var id: String { rawValue }
}

public enum TimerPaletteEntries {
    public static let idPrefix = "timer:"

    public static func items() -> [PaletteItem] {
        [
            PaletteItem(id: idPrefix + TimerRequest.start.rawValue, title: "Start timer", group: .action)
                .adding(keywords: ["tmetric", "track", "time"]),
            PaletteItem(id: idPrefix + TimerRequest.stop.rawValue, title: "Stop timer", group: .action)
                .adding(keywords: ["tmetric", "track", "time"]),
        ]
    }

    public static func request(forItemId id: String) -> TimerRequest? {
        guard id.hasPrefix(idPrefix) else { return nil }
        return TimerRequest(rawValue: String(id.dropFirst(idPrefix.count)))
    }
}

public enum TimerRequestPolicy {
    public static func canStart(note: String) -> Bool {
        !TimerNote.limited(note).isEmpty
    }

    public static func canStop(isTimerRunning: Bool) -> Bool {
        isTimerRunning
    }
}
