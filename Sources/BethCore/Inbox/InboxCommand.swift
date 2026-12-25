import Foundation

public enum InboxCommand: Equatable, Sendable {
    case next
    case previous
    case first
    case open
    case done
    case snoozeOneHour
    case snoozeTomorrow

    public init?(key: String) {
        switch key {
        case "j": self = .next
        case "k": self = .previous
        case "e": self = .done
        case "h": self = .snoozeOneHour
        default: return nil
        }
    }

    public var changesEntry: Bool {
        switch self {
        case .done, .snoozeOneHour, .snoozeTomorrow: true
        case .next, .previous, .first, .open: false
        }
    }
}

public struct InboxList: Equatable, Sendable {
    public var entries: [InboxEntry]
    public var selectedId: String?

    public init(entries: [InboxEntry], selectedId: String?) {
        self.entries = entries
        self.selectedId = selectedId
    }

    public var selected: InboxEntry? {
        entries.first { $0.id == selectedId }
    }

    var ordered: [InboxEntry] {
        InboxSummary.sections(entries).flatMap(\.entries)
    }

    func selection(afterRemoving entry: InboxEntry) -> String? {
        let ordered = ordered
        guard selectedId == entry.id, let index = ordered.firstIndex(where: { $0.id == entry.id }) else { return selectedId }
        let remaining = ordered.filter { $0.id != entry.id }
        return remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)].id
    }
}

public struct InboxCommandOutcome {
    public var selectedId: String?
    public var undo: (@MainActor () -> Void)?
}

@MainActor
public struct InboxCommandRunner {
    public struct Dependencies {
        public var inbox: InboxStore
        public var localTasks: LocalTasksStore
        public var open: @MainActor (InboxEntry) -> Void
        public var dismissFocus: @MainActor (FocusPendingEntry) -> Void
        public var now: () -> Date = { Date() }
        public var calendar: Calendar = .current

        public init(
            inbox: InboxStore, localTasks: LocalTasksStore, open: @escaping @MainActor (InboxEntry) -> Void,
            dismissFocus: @escaping @MainActor (FocusPendingEntry) -> Void
        ) {
            self.inbox = inbox
            self.localTasks = localTasks
            self.open = open
            self.dismissFocus = dismissFocus
        }
    }

    private let dependencies: Dependencies

    public init(_ dependencies: Dependencies) {
        self.dependencies = dependencies
    }

    public static func refusal(for command: InboxCommand, in list: InboxList) -> String? {
        switch command {
        case .next, .previous, .first: return list.entries.isEmpty ? "The Inbox is empty." : nil
        case .open, .done, .snoozeOneHour, .snoozeTomorrow:
            guard let entry = list.selected else { return "Select an Inbox item first." }
            guard command.changesEntry, entry.reason == .focusPending else { return nil }
            return "Dismiss this one on screen. Beth cannot undo that."
        }
    }

    public func run(_ command: InboxCommand, in list: InboxList) -> InboxCommandOutcome? {
        switch command {
        case .next, .previous:
            let offset = command == .next ? 1 : -1
            return InboxCommandOutcome(selectedId: InboxSummary.adjacentId(in: list.entries, from: list.selectedId, offset: offset))
        case .first:
            guard let first = list.ordered.first else { return nil }
            return InboxCommandOutcome(selectedId: first.id)
        case .open:
            guard let entry = list.selected else { return nil }
            dependencies.open(entry)
            return InboxCommandOutcome(selectedId: list.selectedId)
        case .done, .snoozeOneHour, .snoozeTomorrow:
            guard let entry = list.selected else { return nil }
            return apply(command, to: entry, in: list)
        }
    }

    public func apply(_ command: InboxCommand, to entry: InboxEntry, in list: InboxList) -> InboxCommandOutcome? {
        guard command.changesEntry, InboxKeyPolicy.allows(key: command == .done ? "e" : "h", for: entry.reason) else { return nil }
        let selectedId = list.selection(afterRemoving: entry)
        return InboxCommandOutcome(selectedId: selectedId, undo: command == .done ? markDone(entry) : snooze(entry, command: command))
    }

    @discardableResult
    public func markDone(_ entry: InboxEntry) -> (@MainActor () -> Void)? {
        switch entry.content {
        case .localTask(let task):
            let localTasks = dependencies.localTasks
            guard let removed = localTasks.complete(id: task.id) else { return nil }
            return { localTasks.restore(removed) }
        case .focusPending(let pending):
            dependencies.dismissFocus(pending)
            return nil
        case .agent, .workItem, .slack:
            dependencies.inbox.markDone(entry)
            return restorer(for: entry)
        }
    }

    private func snooze(_ entry: InboxEntry, command: InboxCommand) -> (@MainActor () -> Void) {
        let now = dependencies.now()
        let until =
            command == .snoozeTomorrow
            ? InboxSnooze.tomorrowMorning(from: now, calendar: dependencies.calendar) : InboxSnooze.oneHour(from: now)
        dependencies.inbox.snooze(entry, until: until)
        return restorer(for: entry)
    }

    private func restorer(for entry: InboxEntry) -> (@MainActor () -> Void) {
        let inbox = dependencies.inbox
        return { inbox.restore(id: entry.id) }
    }
}
