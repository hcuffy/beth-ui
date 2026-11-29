import Foundation

public enum CalendarAccessState: Sendable, Equatable {
    case notDetermined
    case granted
    case denied
    case restricted
}

public struct CalendarColor: Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public static let gray = CalendarColor(red: 0.56, green: 0.56, blue: 0.58)
}

public struct CalendarInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let sourceTitle: String
    public let color: CalendarColor
}

public struct CalendarGroup: Identifiable, Hashable, Sendable {
    public let sourceTitle: String
    public let calendars: [CalendarInfo]

    public var id: String { sourceTitle }
}

extension CalendarInfo {
    public static func grouped(_ calendars: [CalendarInfo]) -> [CalendarGroup] {
        Dictionary(grouping: calendars, by: \.sourceTitle)
            .map { sourceTitle, members in
                CalendarGroup(
                    sourceTitle: sourceTitle, calendars: members.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending })
            }
            .sorted { $0.sourceTitle.localizedStandardCompare($1.sourceTitle) == .orderedAscending }
    }
}

public struct CalendarEvent: Identifiable, Hashable, Sendable {
    public let eventIdentifier: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let isCancelled: Bool
    public let isDeclined: Bool
    public let calendar: CalendarInfo
    public let location: String?
    public let notes: String?
    public let url: URL?
    public let attendeeCount: Int

    public var id: String { occurrenceKey }

    public var occurrenceKey: String {
        "\(eventIdentifier)@\(Int(startDate.timeIntervalSince1970))"
    }

    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled meeting" : trimmed
    }

    public var joinUrl: URL? {
        MeetingLinkExtractor.firstLink(in: MeetingLinkSources(url: url, location: location, notes: notes))
    }
}

public struct CalendarDay: Identifiable, Hashable, Sendable {
    public let startDate: Date
    public let dayOffset: Int
    public let events: [CalendarEvent]

    public var id: Date { startDate }
}
