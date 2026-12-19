import Foundation
import Synchronization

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

final class FakeCalendarEventSource: CalendarEventSource {
    private struct State {
        var state: CalendarAccessState
        var accessResult: CalendarAccessState
        var calendars: [CalendarInfo] = [CalendarFixtures.workCalendar]
        var events: [CalendarEvent] = []
        var requestCount = 0
        var snapshotCount = 0
        var snapshotDelay = Duration.zero
        var peakInFlight = 0
        var inFlight = 0
        var continuation: AsyncStream<Void>.Continuation?
    }

    private let storage: Mutex<State>

    init(state: CalendarAccessState = .granted, accessResult: CalendarAccessState = .granted) {
        storage = Mutex(State(state: state, accessResult: accessResult))
    }

    var state: CalendarAccessState {
        get { storage.withLock { $0.state } }
        set { storage.withLock { $0.state = newValue } }
    }

    var storedEvents: [CalendarEvent] {
        get { storage.withLock { $0.events } }
        set { storage.withLock { $0.events = newValue } }
    }

    var requestCount: Int { storage.withLock { $0.requestCount } }
    var snapshotCount: Int { storage.withLock { $0.snapshotCount } }
    var peakInFlightSnapshots: Int { storage.withLock { $0.peakInFlight } }

    var snapshotDelay: Duration {
        get { storage.withLock { $0.snapshotDelay } }
        set { storage.withLock { $0.snapshotDelay = newValue } }
    }

    func authorizationState() -> CalendarAccessState { state }

    func requestAccess() async -> CalendarAccessState {
        storage.withLock { state in
            state.requestCount += 1
            state.state = state.accessResult
            return state.accessResult
        }
    }

    func snapshot(in interval: DateInterval) async -> CalendarSnapshot {
        let captured = storage.withLock { state in
            state.snapshotCount += 1
            state.inFlight += 1
            state.peakInFlight = max(state.peakInFlight, state.inFlight)
            return CalendarSnapshot(calendars: state.calendars, events: state.events.filter { interval.contains($0.startDate) })
        }
        try? await Task.sleep(for: snapshotDelay)
        storage.withLock { $0.inFlight -= 1 }
        return captured
    }

    func changes() -> AsyncStream<Void> {
        AsyncStream { continuation in
            self.storage.withLock { $0.continuation = continuation }
        }
    }

    func emitChange() {
        storage.withLock { $0.continuation }?.yield()
    }
}

@MainActor
final class RecordingReminderPoster: ReminderPoster {
    private(set) var posted: [PendingReminder] = []
    private(set) var withdrawn: [String] = []

    func post(_ reminder: PendingReminder) { posted.append(reminder) }

    func withdraw(keys: [String]) { withdrawn.append(contentsOf: keys) }
}
