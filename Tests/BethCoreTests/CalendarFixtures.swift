import Foundation

@testable import BethCore

enum CalendarFixtures {
    static let reference = Date(timeIntervalSince1970: 1_800_000_000)

    static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    static let workCalendar = CalendarInfo(id: "work", title: "Work", sourceTitle: "Example Exchange", color: .gray)
    static let personalCalendar = CalendarInfo(id: "personal", title: "Personal", sourceTitle: "Example Google", color: .gray)

    static func event(
        _ identifier: String,
        startingIn offset: TimeInterval,
        duration: TimeInterval = 1800,
        from now: Date = reference
    ) -> CalendarEvent {
        CalendarEvent(
            eventIdentifier: identifier,
            title: "Meeting \(identifier)",
            startDate: now.addingTimeInterval(offset),
            endDate: now.addingTimeInterval(offset + duration),
            isAllDay: false,
            isCancelled: false,
            isDeclined: false,
            calendar: workCalendar,
            location: nil,
            notes: nil,
            url: nil,
            attendeeCount: 0
        )
    }

    static func event(_ base: CalendarEvent, in calendar: CalendarInfo) -> CalendarEvent {
        CalendarEvent(
            eventIdentifier: base.eventIdentifier, title: base.title, startDate: base.startDate, endDate: base.endDate,
            isAllDay: base.isAllDay, isCancelled: base.isCancelled, isDeclined: base.isDeclined, calendar: calendar,
            location: base.location, notes: base.notes, url: base.url, attendeeCount: base.attendeeCount
        )
    }

    static func event(_ base: CalendarEvent, flags: (isAllDay: Bool, isCancelled: Bool, isDeclined: Bool)) -> CalendarEvent {
        CalendarEvent(
            eventIdentifier: base.eventIdentifier, title: base.title, startDate: base.startDate, endDate: base.endDate,
            isAllDay: flags.isAllDay, isCancelled: flags.isCancelled, isDeclined: flags.isDeclined, calendar: base.calendar,
            location: base.location, notes: base.notes, url: base.url, attendeeCount: base.attendeeCount
        )
    }
}

@MainActor
final class FakeCalendarEventSource: CalendarEventSource {
    var state: CalendarAccessState
    var accessResult: CalendarAccessState
    var storedCalendars: [CalendarInfo] = [CalendarFixtures.workCalendar]
    var storedEvents: [CalendarEvent] = []
    private(set) var requestCount = 0
    private var continuation: AsyncStream<Void>.Continuation?

    init(state: CalendarAccessState = .granted, accessResult: CalendarAccessState = .granted) {
        self.state = state
        self.accessResult = accessResult
    }

    func authorizationState() -> CalendarAccessState { state }

    func requestAccess() async -> CalendarAccessState {
        requestCount += 1
        state = accessResult
        return accessResult
    }

    func calendars() -> [CalendarInfo] { storedCalendars }

    func events(in interval: DateInterval) -> [CalendarEvent] {
        storedEvents.filter { interval.contains($0.startDate) }
    }

    func changes() -> AsyncStream<Void> {
        AsyncStream { continuation in
            self.continuation = continuation
        }
    }

    func emitChange() {
        continuation?.yield()
    }
}

@MainActor
final class RecordingReminderPoster: ReminderPoster {
    private(set) var posted: [PendingReminder] = []
    private(set) var withdrawn: [String] = []

    func post(_ reminder: PendingReminder) { posted.append(reminder) }

    func withdraw(keys: [String]) { withdrawn.append(contentsOf: keys) }
}
