import Foundation

public struct CalendarAgenda: Sendable {
    public static let nextMeetingHorizon: TimeInterval = 3600

    public let events: [CalendarEvent]
    public let now: Date
    public let calendar: Calendar

    public init(events: [CalendarEvent], now: Date, calendar: Calendar = .current) {
        self.events = events
        self.now = now
        self.calendar = calendar
    }

    public var nextMeeting: CalendarEvent? {
        events.first { $0.endDate > now && $0.startDate <= now.addingTimeInterval(Self.nextMeetingHorizon) }
    }

    public func remainingToday(limit: Int) -> [CalendarEvent] {
        let next = nextMeeting
        let remaining = events.filter { event in
            event.endDate > now && calendar.isDate(event.startDate, inSameDayAs: now) && event.id != next?.id
        }
        return Array(remaining.prefix(limit))
    }

    public var days: [CalendarDay] {
        let todayStart = calendar.startOfDay(for: now)
        return (0...1).compactMap { offset in
            guard let dayStart = calendar.date(byAdding: .day, value: offset, to: todayStart) else { return nil }
            let dayEvents = events.filter { calendar.isDate($0.startDate, inSameDayAs: dayStart) }
            return CalendarDay(startDate: dayStart, dayOffset: offset, events: dayEvents)
        }
    }
}
