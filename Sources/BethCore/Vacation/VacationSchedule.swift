import Foundation

public struct VacationReturnDay: Equatable, Hashable, Sendable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    public init?(storedValue: String) {
        let parts = storedValue.split(separator: "-", omittingEmptySubsequences: false).compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]), parts[0] > 0 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    public var storedValue: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public func startOfDay(in calendar: Calendar) -> Date {
        let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantFuture
        return calendar.startOfDay(for: noon)
    }
}

public enum VacationSchedule {
    public static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    public static func endsAt(returnDay: VacationReturnDay, calendar: Calendar) -> Date {
        returnDay.startOfDay(in: calendar)
    }

    public static func hasEnded(returnDay: VacationReturnDay?, at now: Date, calendar: Calendar) -> Bool {
        guard let returnDay else { return false }
        return now >= endsAt(returnDay: returnDay, calendar: calendar)
    }

    public static func earliestReturnDay(after now: Date, calendar: Calendar) -> VacationReturnDay {
        day(after: now, offset: 1, calendar: calendar)
    }

    public static func suggestedReturnDay(after now: Date, calendar: Calendar) -> VacationReturnDay {
        day(after: now, offset: 7, calendar: calendar)
    }

    private static func day(after now: Date, offset: Int, calendar: Calendar) -> VacationReturnDay {
        let today = calendar.startOfDay(for: now)
        let target = calendar.date(byAdding: .day, value: offset, to: today) ?? today.addingTimeInterval(TimeInterval(offset) * 86400)
        return VacationReturnDay(date: target, calendar: calendar)
    }
}
