import Foundation

public enum VacationSchedule {
    public static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    public static func endsAt(returnDate: Date, calendar: Calendar) -> Date {
        calendar.startOfDay(for: returnDate)
    }

    public static func hasEnded(returnDate: Date?, at now: Date, calendar: Calendar) -> Bool {
        guard let returnDate else { return false }
        return now >= endsAt(returnDate: returnDate, calendar: calendar)
    }

    public static func earliestReturnDate(after now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86400)
    }

    public static func suggestedReturnDate(after now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: 7, to: today) ?? today.addingTimeInterval(7 * 86400)
    }
}
