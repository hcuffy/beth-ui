import Foundation

public struct ReminderFormatter: Sendable {
    public var locale: Locale
    public var timeZone: TimeZone

    public init(locale: Locale = .current, timeZone: TimeZone = .autoupdatingCurrent) {
        self.locale = locale
        self.timeZone = timeZone
    }

    public func title(for decision: ReminderDecision, now: Date) -> String {
        let label = relativeLabel(for: decision.event, now: now)
        guard decision.kind == .upcoming, label != "now" else { return "\(decision.event.displayTitle) starting now" }
        return "\(decision.event.displayTitle) \(label)"
    }

    public func body(for event: CalendarEvent) -> String {
        "\(timeRange(for: event)) · \(event.calendar.title)"
    }

    public func timeRange(for event: CalendarEvent) -> String {
        "\(time(event.startDate)) – \(time(event.endDate))"
    }

    public func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: .autoupdatingCurrent, timeZone: timeZone))
    }

    public func relativeLabel(for event: CalendarEvent, now: Date) -> String {
        let remaining = event.startDate.timeIntervalSince(now)
        guard remaining > 0 else { return "now" }
        let minutes = Int((remaining / 60).rounded(.up))
        guard minutes >= 60 else { return "in \(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "in \(hours) h" : "in \(hours) h \(rest) min"
    }
}
