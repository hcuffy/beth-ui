import Foundation

public enum ReminderKind: Sendable, Equatable {
    case upcoming
    case startingNow
}

public struct ReminderDecision: Sendable, Equatable {
    public let event: CalendarEvent
    public let kind: ReminderKind
}

public struct ReminderPlanRequest: Sendable {
    public let events: [CalendarEvent]
    public let now: Date
    public let leadTime: TimeInterval
}

public struct ReminderPlan: Sendable, Equatable {
    public let reminders: [ReminderDecision]
    public let withdrawnKeys: [String]
}

public struct ReminderScheduler: Sendable {
    public static let staleStartThreshold: TimeInterval = 300
    private static let retention: TimeInterval = 86400

    private var postedStarts: [String: Date] = [:]
    private var snoozedUntil: [String: Date] = [:]

    public init() {}

    public mutating func plan(_ request: ReminderPlanRequest) -> ReminderPlan {
        let now = request.now
        let currentKeys = Set(request.events.map(\.occurrenceKey))
        let withdrawn = dropMissing(currentKeys: currentKeys, now: now)
        var reminders: [ReminderDecision] = []
        for event in request.events.sorted(by: { $0.startDate < $1.startDate }) where event.endDate > now {
            guard let kind = kind(for: event, request: request) else { continue }
            postedStarts[event.occurrenceKey] = event.startDate
            reminders.append(ReminderDecision(event: event, kind: kind))
        }
        return ReminderPlan(reminders: reminders, withdrawnKeys: withdrawn)
    }

    public mutating func snooze(key: String, until date: Date) {
        postedStarts[key] = nil
        snoozedUntil[key] = date
    }

    public mutating func reset() {
        postedStarts = [:]
        snoozedUntil = [:]
    }

    private mutating func kind(for event: CalendarEvent, request: ReminderPlanRequest) -> ReminderKind? {
        let key = event.occurrenceKey
        let now = request.now
        let hasStarted = event.startDate <= now
        if let snoozeEnd = snoozedUntil[key] {
            guard now >= snoozeEnd else { return nil }
            snoozedUntil[key] = nil
            return hasStarted ? .startingNow : .upcoming
        }
        guard postedStarts[key] == nil else { return nil }
        if hasStarted {
            return now.timeIntervalSince(event.startDate) <= Self.staleStartThreshold ? .startingNow : nil
        }
        return event.startDate.timeIntervalSince(now) <= request.leadTime ? .upcoming : nil
    }

    private mutating func dropMissing(currentKeys: Set<String>, now: Date) -> [String] {
        var withdrawn: [String] = []
        for (key, start) in postedStarts where !currentKeys.contains(key) {
            if start > now {
                withdrawn.append(key)
                postedStarts[key] = nil
            } else if start < now.addingTimeInterval(-Self.retention) {
                postedStarts[key] = nil
            }
        }
        for key in snoozedUntil.keys where !currentKeys.contains(key) {
            snoozedUntil[key] = nil
        }
        return withdrawn.sorted()
    }
}
