import Foundation
import Observation

public struct CalendarStoreDependencies {
    public let source: any CalendarEventSource
    public let poster: any ReminderPoster
    public var now: @MainActor @Sendable () -> Date = { Date() }
    public var calendar: Calendar = .current
    public var formatter = ReminderFormatter()

    public init(source: any CalendarEventSource, poster: any ReminderPoster) {
        self.source = source
        self.poster = poster
    }
}

@MainActor
@Observable
public final class CalendarStore {
    public static let tickInterval: Duration = .seconds(30)
    public static let ticksPerRefresh = 10
    public static let snoozeInterval: TimeInterval = 60

    public private(set) var accessState: CalendarAccessState
    public private(set) var calendars: [CalendarInfo] = []
    public private(set) var currentDate: Date
    public private(set) var isRunning = false
    private var fetchedEvents: [CalendarEvent] = []

    @ObservationIgnored private let dependencies: CalendarStoreDependencies
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var scheduler = ReminderScheduler()
    @ObservationIgnored private var ticksSinceRefresh = 0
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var changeTask: Task<Void, Never>?

    public init(dependencies: CalendarStoreDependencies, settings: AppSettings) {
        self.dependencies = dependencies
        self.settings = settings
        accessState = dependencies.source.authorizationState()
        currentDate = dependencies.now()
    }

    public var events: [CalendarEvent] {
        CalendarEventFilter.visible(fetchedEvents, excludingCalendars: settings.excludedCalendarIds)
    }

    public var agenda: CalendarAgenda {
        CalendarAgenda(events: events, now: currentDate, calendar: dependencies.calendar)
    }

    public var formatter: ReminderFormatter { dependencies.formatter }

    public var calendarGroups: [CalendarGroup] { CalendarInfo.grouped(calendars) }

    public func event(id: String) -> CalendarEvent? {
        events.first { $0.id == id }
    }

    public func relativeLabel(for event: CalendarEvent) -> String {
        dependencies.formatter.relativeLabel(for: event, now: currentDate)
    }

    public func isCalendarIncluded(_ calendarId: String) -> Bool {
        !settings.excludedCalendarIds.contains(calendarId)
    }

    public func setCalendar(_ calendarId: String, isIncluded: Bool) {
        if isIncluded {
            settings.excludedCalendarIds.remove(calendarId)
        } else {
            settings.excludedCalendarIds.insert(calendarId)
        }
    }

    public func startIfEnabled() {
        refreshAccessState()
        guard settings.calendarRemindersEnabled, accessState == .granted else { return }
        start()
    }

    public func refreshAccessState() {
        accessState = dependencies.source.authorizationState()
        if accessState != .granted, isRunning {
            stop()
        }
    }

    public func setRemindersEnabled(_ isEnabled: Bool) async {
        guard isEnabled else {
            settings.calendarRemindersEnabled = false
            stop()
            return
        }
        accessState = await dependencies.source.requestAccess()
        guard accessState == .granted else {
            settings.calendarRemindersEnabled = false
            return
        }
        settings.calendarRemindersEnabled = true
        start()
    }

    public func start() {
        guard !isRunning, accessState == .granted else { return }
        isRunning = true
        refresh()
        evaluateReminders()
        let changes = dependencies.source.changes()
        changeTask = Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                self.handleChange()
            }
        }
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.tickInterval)
                guard let self, !Task.isCancelled else { return }
                self.tick()
            }
        }
    }

    public func stop() {
        tickTask?.cancel()
        changeTask?.cancel()
        tickTask = nil
        changeTask = nil
        isRunning = false
        fetchedEvents = []
        calendars = []
        scheduler.reset()
    }

    public func refreshNow() {
        guard isRunning else { return }
        refresh()
    }

    public func handleWake() {
        guard isRunning else { return }
        refresh()
        evaluateReminders()
    }

    public func snooze(key: String) {
        scheduler.snooze(key: key, until: dependencies.now().addingTimeInterval(Self.snoozeInterval))
    }

    public func refresh() {
        accessState = dependencies.source.authorizationState()
        currentDate = dependencies.now()
        guard accessState == .granted else {
            fetchedEvents = []
            calendars = []
            return
        }
        ticksSinceRefresh = 0
        calendars = dependencies.source.calendars()
        fetchedEvents = dependencies.source.events(in: fetchInterval(now: currentDate))
    }

    public func evaluateReminders() {
        guard isRunning, settings.calendarRemindersEnabled else { return }
        let now = dependencies.now()
        currentDate = now
        let request = ReminderPlanRequest(events: events, now: now, leadTime: TimeInterval(settings.calendarLeadMinutes * 60))
        let plan = scheduler.plan(request)
        if !plan.withdrawnKeys.isEmpty {
            dependencies.poster.withdraw(keys: plan.withdrawnKeys)
        }
        for decision in plan.reminders {
            dependencies.poster.post(pendingReminder(for: decision, now: now))
        }
    }

    func tick() {
        ticksSinceRefresh += 1
        if ticksSinceRefresh >= Self.ticksPerRefresh {
            refresh()
        }
        evaluateReminders()
    }

    func handleChange() {
        refresh()
        evaluateReminders()
    }

    private func fetchInterval(now: Date) -> DateInterval {
        let calendar = dependencies.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 2, to: start) ?? start.addingTimeInterval(2 * 86400)
        return DateInterval(start: start, end: end)
    }

    private func pendingReminder(for decision: ReminderDecision, now: Date) -> PendingReminder {
        PendingReminder(
            key: decision.event.occurrenceKey,
            title: dependencies.formatter.title(for: decision, now: now),
            body: dependencies.formatter.body(for: decision.event),
            joinUrl: decision.event.joinUrl,
            isTimeSensitive: settings.calendarTimeSensitive
        )
    }
}
