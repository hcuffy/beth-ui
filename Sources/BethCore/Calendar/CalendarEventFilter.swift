import Foundation

public enum CalendarEventFilter {
    public static func visible(_ events: [CalendarEvent], excludingCalendars excludedCalendarIds: Set<String>) -> [CalendarEvent] {
        var seenKeys: Set<String> = []
        return
            events
            .filter { event in
                !event.isAllDay && !event.isCancelled && !event.isDeclined && !excludedCalendarIds.contains(event.calendar.id)
            }
            .sorted { first, second in
                if first.startDate != second.startDate { return first.startDate < second.startDate }
                return first.displayTitle < second.displayTitle
            }
            .filter { seenKeys.insert($0.occurrenceKey).inserted }
    }
}
