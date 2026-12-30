import Foundation
import Observation

public struct VacationStoreDependencies: Sendable {
    public var makeClient: @MainActor @Sendable () -> (any SlackVacationMessaging)?
    public var storage: VacationStorage?
    public var now: @Sendable () -> Date = { Date() }
    public var timeZone = TimeZone.autoupdatingCurrent
    public var locale = Locale.current
    public var interval = Duration.seconds(60)
    public var supervisor: FeatureSupervisor?
    public var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    public init(makeClient: @escaping @MainActor @Sendable () -> (any SlackVacationMessaging)?, storage: VacationStorage? = nil) {
        self.makeClient = makeClient
        self.storage = storage
    }
}

@MainActor
@Observable
public final class VacationStore {
    static let maximumRepliedEntries = 500
    static let failureBackoff: TimeInterval = 300
    static let maximumMentionAttempts = 3

    public internal(set) var replied: [VacationRepliedEntry] = []
    public internal(set) var slackProblem: FocusSlackProblem?
    public internal(set) var mentionsNote: String?
    public internal(set) var storageProblem: String?

    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let dependencies: VacationStoreDependencies
    @ObservationIgnored let supervisor: FeatureSupervisor
    @ObservationIgnored var startedAt: Date?
    @ObservationIgnored var sessionId = 0
    @ObservationIgnored var account: SlackAccount?
    @ObservationIgnored var pollProblem: FocusSlackProblem?
    @ObservationIgnored var sendsAreBlocked = false
    @ObservationIgnored var sendsInFlight = Set<String>()
    @ObservationIgnored var backoff: [String: Date] = [:]
    @ObservationIgnored var rateLimitedUntil: Date?
    @ObservationIgnored var channelScans: [String: FocusChannelScan] = [:]
    @ObservationIgnored var attempts: [String: VacationSendAttempt] = [:]
    @ObservationIgnored var answeredMentions = Set<String>()
    @ObservationIgnored var isPolling = false
    @ObservationIgnored var isRetryPending = false
    @ObservationIgnored var hasStarted = false
    @ObservationIgnored var isLoaded = false
    @ObservationIgnored lazy var poller = SupervisedPoller(
        configuration: PollerConfiguration(feature: .vacation, interval: dependencies.interval, sleep: dependencies.sleep),
        supervisor: supervisor
    ) { [weak self] in
        await self?.poll()
    }

    public init(settings: AppSettings, dependencies: VacationStoreDependencies) {
        self.settings = settings
        self.dependencies = dependencies
        supervisor = dependencies.supervisor ?? .untracked()
        supervisor.markSupervised(.vacation)
    }

    public var isEnabled: Bool { settings.vacation.isEnabled }
    public var calendar: Calendar { VacationSchedule.calendar(in: dependencies.timeZone) }
    public var isActive: Bool { settings.vacation.isActive(at: dependencies.now(), calendar: calendar) }
    public var canEnable: Bool { !settings.vacation.hasEnded(at: dependencies.now(), calendar: calendar) }
    public var earliestReturnDate: Date {
        VacationSchedule.earliestReturnDay(after: dependencies.now(), calendar: calendar).startOfDay(in: calendar)
    }

    public var returnDate: Date {
        settings.vacation.returnDay?.startOfDay(in: calendar) ?? earliestReturnDate
    }

    public func setReturnDate(_ date: Date) {
        settings.vacation.returnDay = VacationReturnDay(date: date, calendar: calendar)
    }

    public var status: VacationStatus {
        if let storageProblem { return .problem(.message(storageProblem)) }
        guard isEnabled else { return .off }
        guard supervisor.isAllowed(.vacation) else { return .paused }
        if let slackProblem { return .problem(slackProblem) }
        return .active(replies: replied.count)
    }

    public var bannerText: String {
        if let storageProblem { return storageProblem }
        guard status != .paused else {
            return "Vacation Mode is paused. Beth is not answering Slack messages or mentions. Resume it to start again."
        }
        let until = returnDateText.map { " until \($0)" } ?? ""
        return "Vacation Mode is on\(until). Beth answers Slack messages and mentions for you."
    }

    public var replyPreview: String {
        VacationReplyTemplate.text(for: replyContext)
    }

    public var returnDateText: String? {
        settings.vacation.effectiveReturnDay.map { VacationReplyTemplate.dateText($0, context: replyContext) }
    }

    var replyContext: VacationReplyContext {
        VacationReplyContext(
            message: settings.vacation.customMessage, returnDay: settings.vacation.effectiveReturnDay, timeZone: dependencies.timeZone,
            locale: dependencies.locale)
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        guard let storage = dependencies.storage else { return }
        let saved: VacationState
        do {
            saved = try storage.load()
        } catch {
            storageProblem = StoredFile.autoReplyLoadMessage(error, path: storage.path)
            return
        }
        guard isEnabled else { return }
        startedAt = saved.startedAt
        let interrupted = saved.attemptedKeys.subtracting(saved.replied.map(\.key)).sorted()
        let assumedSent = interrupted.map { VacationRepliedEntry(key: $0, repliedAt: dependencies.now()) }
        replied = Array((saved.replied + assumedSent).suffix(Self.maximumRepliedEntries))
    }

    public func start() {
        guard !hasStarted else { return }
        hasStarted = true
        load()
        if !expireIfNeeded(), isEnabled, startedAt == nil {
            startedAt = dependencies.now()
            persist()
        }
        reconcile()
    }

    public func setEnabled(_ enabled: Bool) {
        load()
        guard enabled != isEnabled else { return }
        if enabled {
            guard canEnable, storageProblem == nil else { return }
            settings.vacation.isEnabled = true
            startedAt = dependencies.now()
            beginSession()
        } else {
            turnOff()
        }
        persist()
        reconcile()
    }

    public func setReturnDateEnabled(_ enabled: Bool) {
        settings.vacation.setReturnDateEnabled(enabled, now: dependencies.now(), calendar: calendar)
    }

    public func retry() {
        resetForRetry()
        isRetryPending = isPolling
        Task { await poll() }
    }

    @discardableResult
    func expireIfNeeded() -> Bool {
        guard isEnabled, settings.vacation.hasEnded(at: dependencies.now(), calendar: calendar) else { return false }
        turnOff()
        persist()
        reconcile()
        return true
    }

    private func turnOff() {
        settings.vacation.isEnabled = false
        startedAt = nil
        beginSession()
    }

    private func beginSession() {
        sessionId += 1
        replied = []
        attempts.removeAll()
        answeredMentions.removeAll()
        rateLimitedUntil = nil
        backoff.removeAll()
        channelScans.removeAll()
        resetForRetry()
    }

    func resetForRetry() {
        slackProblem = nil
        pollProblem = nil
        mentionsNote = nil
        sendsAreBlocked = false
        account = nil
    }

    func persist() {
        guard storageProblem == nil, let storage = dependencies.storage else { return }
        do {
            var state = VacationState(startedAt: startedAt, replied: replied)
            state.attemptedKeys = Set(attempts.keys)
            try storage.save(state)
        } catch {
            storageProblem = StoredFile.autoReplySaveMessage(error, path: storage.path)
        }
    }

    func reconcile() {
        guard hasStarted else { return }
        if isEnabled {
            poller.start()
        } else {
            poller.stop()
        }
    }
}
