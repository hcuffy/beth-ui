import Foundation

@MainActor
public protocol CalendarEventSource {
    func authorizationState() -> CalendarAccessState
    func requestAccess() async -> CalendarAccessState
    func calendars() -> [CalendarInfo]
    func events(in interval: DateInterval) -> [CalendarEvent]
    func changes() -> AsyncStream<Void>
}
