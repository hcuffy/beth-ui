import Foundation

public struct CalendarSnapshot: Equatable, Sendable {
    public var calendars: [CalendarInfo]
    public var events: [CalendarEvent]

    public init(calendars: [CalendarInfo], events: [CalendarEvent]) {
        self.calendars = calendars
        self.events = events
    }
}

public protocol CalendarEventSource: Sendable {
    func authorizationState() -> CalendarAccessState
    func requestAccess() async -> CalendarAccessState
    func snapshot(in interval: DateInterval) async -> CalendarSnapshot
    func changes() -> AsyncStream<Void>
}
