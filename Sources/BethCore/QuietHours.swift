import Foundation

public struct QuietHours: Equatable, Sendable {
    public static let minutesPerDay = 24 * 60
    public static let defaultStartMinute = 22 * 60
    public static let defaultEndMinute = 7 * 60

    public var isEnabled: Bool
    public var startMinute: Int
    public var endMinute: Int
    public var mutedUntil: Date?

    public init(
        isEnabled: Bool = false, startMinute: Int = defaultStartMinute, endMinute: Int = defaultEndMinute, mutedUntil: Date? = nil
    ) {
        self.mutedUntil = mutedUntil
        self.isEnabled = isEnabled
        self.startMinute = Self.clamped(startMinute)
        self.endMinute = Self.clamped(endMinute)
    }

    public static func clamped(_ minute: Int) -> Int {
        min(max(minute, 0), minutesPerDay - 1)
    }

    public func isMuted(at date: Date) -> Bool {
        guard let mutedUntil else { return false }
        return date < mutedUntil
    }

    public func isQuiet(at date: Date, calendar: Calendar = .current) -> Bool {
        guard !isMuted(at: date) else { return true }
        guard isEnabled, startMinute != endMinute else { return false }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if startMinute < endMinute { return minute >= startMinute && minute < endMinute }
        return minute >= startMinute || minute < endMinute
    }
}

public enum MuteDuration: CaseIterable, Sendable {
    case oneHour
    case fourHours
    case untilTurnedOff

    public var title: String {
        switch self {
        case .oneHour: "For 1 hour"
        case .fourHours: "For 4 hours"
        case .untilTurnedOff: "Until I turn it off"
        }
    }

    public func end(from date: Date) -> Date {
        switch self {
        case .oneHour: date.addingTimeInterval(3600)
        case .fourHours: date.addingTimeInterval(4 * 3600)
        case .untilTurnedOff: .distantFuture
        }
    }
}

extension AppSettings {
    public var quietHours: QuietHours {
        QuietHours(isEnabled: quietHoursEnabled, startMinute: quietHoursStartMinute, endMinute: quietHoursEndMinute, mutedUntil: mutedUntil)
    }
}
