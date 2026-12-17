import Foundation

public struct ConnectorMeeting: Equatable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date

    public init(title: String, start: Date, end: Date) {
        self.title = title
        self.start = start
        self.end = end
    }
}

public struct ConnectorInboxItem: Equatable, Sendable {
    public var group: InboxGroup
    public var title: String?

    public init(group: InboxGroup, title: String?) {
        self.group = group
        self.title = title
    }
}

public struct ConnectorTimerInfo: Equatable, Sendable {
    public var isRunning: Bool
    public var elapsed: String?
    public var note: String?

    public init(isRunning: Bool, elapsed: String? = nil, note: String? = nil) {
        self.isRunning = isRunning
        self.elapsed = elapsed
        self.note = note
    }

    public init(timer: TMetricTimer?, now: Date) {
        guard let timer else {
            self.init(isRunning: false)
            return
        }
        self.init(isRunning: true, elapsed: timer.elapsedText(now: now), note: timer.taskName)
    }
}

public struct ConnectorTodayInput: Sendable {
    public var now: Date
    public var meetings: [ConnectorMeeting]?
    public var inboxItems: [ConnectorInboxItem]
    public var timer: ConnectorTimerInfo?

    public init(now: Date, meetings: [ConnectorMeeting]?, inboxItems: [ConnectorInboxItem], timer: ConnectorTimerInfo?) {
        self.now = now
        self.meetings = meetings
        self.inboxItems = inboxItems
        self.timer = timer
    }

    public init(now: Date, agenda: CalendarAgenda?, entries: [InboxEntry], timer: ConnectorTimerInfo?) {
        let today = agenda?.days.first?.events ?? []
        let meetings = agenda.map { _ in today.map { ConnectorMeeting(title: $0.displayTitle, start: $0.startDate, end: $0.endDate) } }
        let items = entries.map { entry in ConnectorInboxItem(group: InboxGroup(reason: entry.reason), title: Self.title(of: entry)) }
        self.init(now: now, meetings: meetings, inboxItems: items, timer: timer)
    }

    private static func title(of entry: InboxEntry) -> String? {
        switch entry.content {
        case .agent(let snapshot): snapshot.title
        case .workItem(let item): "\(item.identifier) \(item.title)"
        case .slack, .focusPending: nil
        case .localTask(let task): task.title
        }
    }
}
