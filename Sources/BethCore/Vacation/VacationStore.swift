import Foundation
import Observation

public struct VacationStoreDependencies: Sendable {
    public var makeClient: @MainActor @Sendable () -> (any SlackVacationMessaging)?
    public var storage: VacationStorage?
    public var now: @Sendable () -> Date = { Date() }
    public var timeZone = TimeZone.current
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

    public internal(set) var replied: [VacationRepliedEntry] = []
    public internal(set) var slackProblem: FocusSlackProblem?

    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let dependencies: VacationStoreDependencies
    @ObservationIgnored let supervisor: FeatureSupervisor
    @ObservationIgnored var startedAt: Date?
    @ObservationIgnored var account: SlackAccount?
    @ObservationIgnored var pollProblem: FocusSlackProblem?
    @ObservationIgnored var sendsAreBlocked = false
    @ObservationIgnored var sendsInFlight = Set<String>()
    @ObservationIgnored var backoff: [String: Date] = [:]
    @ObservationIgnored var rateLimitedUntil: Date?
    @ObservationIgnored var channelScans: [String: FocusChannelScan] = [:]
    @ObservationIgnored var attempts: [String: VacationSendAttempt] = [:]
    @ObservationIgnored var isPolling = false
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
    public var earliestReturnDate: Date { VacationSchedule.earliestReturnDate(after: dependencies.now(), calendar: calendar) }

    public var status: VacationStatus {
        guard isEnabled else { return .off }
        if let slackProblem { return .problem(slackProblem) }
        return .active(replies: replied.count)
    }

    public var replyPreview: String {
        VacationReplyTemplate.text(for: replyContext)
    }

    public var returnDateText: String? {
        settings.vacation.effectiveReturnDate.map { VacationReplyTemplate.dateText($0, context: replyContext) }
    }

    var replyContext: VacationReplyContext {
        VacationReplyContext(
            message: settings.vacation.customMessage, returnDate: settings.vacation.effectiveReturnDate, timeZone: dependencies.timeZone,
            locale: dependencies.locale)
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        guard isEnabled else { return }
        let saved = dependencies.storage?.load() ?? VacationState()
        startedAt = saved.startedAt
        replied = Array(saved.replied.suffix(Self.maximumRepliedEntries))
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
            guard canEnable else { return }
            settings.vacation.isEnabled = true
            startedAt = dependencies.now()
            replied = []
            attempts.removeAll()
            resetProblems()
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
        resetProblems()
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
        replied = []
        attempts.removeAll()
        resetProblems()
    }

    func resetProblems() {
        slackProblem = nil
        pollProblem = nil
        sendsAreBlocked = false
        rateLimitedUntil = nil
        backoff.removeAll()
        channelScans.removeAll()
        account = nil
    }

    func persist() {
        try? dependencies.storage?.save(VacationState(startedAt: startedAt, replied: replied))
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
