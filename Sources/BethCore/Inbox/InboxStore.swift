import Foundation
import Observation

public enum InboxSnooze {
    public static func oneHour(from date: Date) -> Date {
        date.addingTimeInterval(3600)
    }

    public static func tomorrowMorning(from date: Date, calendar: Calendar) -> Date {
        let startOfToday = calendar.startOfDay(for: date)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday.addingTimeInterval(86400)
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow.addingTimeInterval(9 * 3600)
    }
}

public struct InboxIssueObservation: Sendable {
    public var issues: [WorkItem]
    public var loadedSources: Set<TaskSource>

    public init(issues: [WorkItem], loadedSources: Set<TaskSource>) {
        self.issues = issues
        self.loadedSources = loadedSources
    }
}

public enum InboxChange: Equatable, Sendable {
    case record(id: String, previous: InboxTriageRecord?)
    case knownIssue(id: String, previous: Date?)
    case combined([InboxChange])
}

@MainActor
@Observable
public final class InboxStore {
    public private(set) var memory: InboxMemory = .empty
    public private(set) var storageProblem: String?

    @ObservationIgnored private let storage: InboxTriageStorage?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var isLoaded = false
    private static let refreshAge: TimeInterval = 24 * 60 * 60

    public init(storage: InboxTriageStorage? = nil, now: @escaping () -> Date = { Date() }) {
        self.storage = storage
        self.now = now
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        guard let storage else { return }
        do {
            memory = try storage.load(now: now())
        } catch {
            storageProblem = error.message(path: storage.path)
        }
    }

    public var records: [String: InboxTriageRecord] { memory.records }

    public func visible(_ entries: [InboxEntry]) -> [InboxEntry] {
        let current = now()
        return entries.filter { entry in
            guard let record = memory.records[entry.id] else { return true }
            switch record.state {
            case .done(let revision): return revision != entry.revision
            case .snoozed(let until): return until <= current
            }
        }
    }

    public func isSeen(_ entry: InboxEntry) -> Bool {
        guard entry.reason != .focusPending else { return false }
        guard let seen = memory.seen[entry.id]?.revision else { return false }
        return seen == entry.revision || Self.lostOnlyUnreadIds(from: seen, to: entry.revision)
    }

    private static func lostOnlyUnreadIds(from seen: String, to current: String) -> Bool {
        current == InboxRevision.assigned && seen.hasPrefix(InboxRevision.assigned + ":")
    }

    public func unseen(_ entries: [InboxEntry]) -> [InboxEntry] {
        entries.filter { !isSeen($0) }
    }

    public func markSeen(_ entry: InboxEntry) {
        markSeen([entry])
    }

    public func markSeen(_ entries: [InboxEntry]) {
        load()
        let current = now()
        var updated = memory.seen
        for entry in entries where entry.reason != .focusPending && updated[entry.id]?.revision != entry.revision {
            updated[entry.id] = InboxSeenRecord(revision: entry.revision, recordedAt: current)
        }
        guard updated != memory.seen else { return }
        memory.seen = updated
        persist()
    }

    public func newIssueIds(in items: [WorkItem]) -> Set<String> {
        Set(
            Self.trackedIssues(items).filter { memory.baselinedSources.contains($0.source.rawValue) && memory.knownIssues[$0.id] == nil }
                .map(\.id))
    }

    public func observe(_ observation: InboxIssueObservation) {
        load()
        let current = now()
        var updated = memory
        for source in observation.loadedSources where source != .linear && !updated.baselinedSources.contains(source.rawValue) {
            updated.baselinedSources.insert(source.rawValue)
            for issue in Self.trackedIssues(observation.issues) where issue.source == source { updated.knownIssues[issue.id] = current }
        }
        for issue in Self.trackedIssues(observation.issues) {
            guard let seen = updated.knownIssues[issue.id], current.timeIntervalSince(seen) > Self.refreshAge else { continue }
            updated.knownIssues[issue.id] = current
        }
        guard updated != memory else { return }
        memory = updated
        persist()
    }

    @discardableResult
    public func markDone(_ entry: InboxEntry) -> InboxChange? {
        load()
        guard entry.reason != .focusPending else { return nil }
        let done = InboxTriageRecord(state: .done(revision: entry.revision), recordedAt: now())
        guard entry.reason == .newAssignment, case .workItem(let item) = entry.content else { return record(done, for: entry.id) }
        let known = InboxChange.knownIssue(id: item.id, previous: memory.knownIssues[item.id])
        memory.knownIssues[item.id] = now()
        return .combined([known, record(done, for: entry.id)])
    }

    @discardableResult
    public func snooze(_ entry: InboxEntry, until date: Date) -> InboxChange? {
        load()
        guard entry.reason != .focusPending else { return nil }
        return record(InboxTriageRecord(state: .snoozed(until: date), recordedAt: now()), for: entry.id)
    }

    public func restore(id: String) {
        load()
        guard memory.records.removeValue(forKey: id) != nil else { return }
        persist()
    }

    public func revert(_ change: InboxChange) {
        load()
        apply(reverting: change)
        persist()
    }

    private func apply(reverting change: InboxChange) {
        switch change {
        case .record(let id, let previous): memory.records[id] = previous
        case .knownIssue(let id, let previous): memory.knownIssues[id] = previous
        case .combined(let changes): changes.forEach { apply(reverting: $0) }
        }
    }

    private static func trackedIssues(_ items: [WorkItem]) -> [WorkItem] {
        items.filter { $0.kind == .issue && ($0.source == .github || $0.source == .gitlab) }
    }

    private func record(_ record: InboxTriageRecord, for id: String) -> InboxChange {
        let change = InboxChange.record(id: id, previous: memory.records[id])
        memory.records[id] = record
        persist()
        return change
    }

    private func persist() {
        guard storageProblem == nil, let storage else { return }
        do {
            try storage.save(memory, now: now())
        } catch let error as StoredFileProblem {
            storageProblem = error.message(path: storage.path)
        } catch {
            return
        }
    }
}
