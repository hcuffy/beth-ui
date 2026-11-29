import CoreGraphics
import EventKit
import Foundation

@MainActor
public final class EventKitCalendarSource: CalendarEventSource {
    private let store = EKEventStore()

    public init() {}

    public func authorizationState() -> CalendarAccessState {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        case .denied, .writeOnly: .denied
        @unknown default: .denied
        }
    }

    public func requestAccess() async -> CalendarAccessState {
        do {
            _ = try await store.requestFullAccessToEvents()
        } catch {
            return authorizationState()
        }
        return authorizationState()
    }

    public func calendars() -> [CalendarInfo] {
        store.calendars(for: .event).map(Self.info)
    }

    public func events(in interval: DateInterval) -> [CalendarEvent] {
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
        return store.events(matching: predicate).compactMap(Self.event)
    }

    public func changes() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                    continuation.yield()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func info(_ calendar: EKCalendar) -> CalendarInfo {
        CalendarInfo(
            id: calendar.calendarIdentifier,
            title: calendar.title,
            sourceTitle: calendar.source?.title ?? "Other",
            color: color(calendar.cgColor)
        )
    }

    private static func color(_ cgColor: CGColor?) -> CalendarColor {
        guard let cgColor, let space = CGColorSpace(name: CGColorSpace.sRGB),
            let converted = cgColor.converted(to: space, intent: .defaultIntent, options: nil),
            let components = converted.components, components.count >= 3
        else { return .gray }
        return CalendarColor(red: Double(components[0]), green: Double(components[1]), blue: Double(components[2]))
    }

    private static func event(_ event: EKEvent) -> CalendarEvent? {
        guard let startDate = event.startDate, let endDate = event.endDate, let calendar = event.calendar else { return nil }
        let attendees = event.attendees ?? []
        return CalendarEvent(
            eventIdentifier: event.eventIdentifier ?? event.calendarItemIdentifier,
            title: event.title ?? "",
            startDate: startDate,
            endDate: endDate,
            isAllDay: event.isAllDay,
            isCancelled: event.status == .canceled,
            isDeclined: attendees.contains { $0.isCurrentUser && $0.participantStatus == .declined },
            calendar: info(calendar),
            location: event.location,
            notes: event.notes,
            url: event.url,
            attendeeCount: attendees.count
        )
    }
}
