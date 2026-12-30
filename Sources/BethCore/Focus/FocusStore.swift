import CryptoKit
import Foundation
import Observation

public struct FocusStoreDependencies: Sendable {
    public var makeClient: @MainActor @Sendable () -> (any SlackDirectMessaging)?
    public var storage: FocusPendingStorage?
    public var now: @Sendable () -> Date = { Date() }
    public var timeZone = TimeZone.autoupdatingCurrent
    public var locale = Locale.current
    public var activeInterval = Duration.seconds(60)
    public var idleInterval = Duration.seconds(120)
    public var supervisor: FeatureSupervisor?
    public var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    public init(makeClient: @escaping @MainActor @Sendable () -> (any SlackDirectMessaging)?, storage: FocusPendingStorage? = nil) {
        self.makeClient = makeClient
        self.storage = storage
    }
}

struct FocusPollContext: Sendable {
    var account: SlackAccount
    var ownerName: String?
}

struct FocusSendAttempt: Codable, Equatable {
    var textDigest: String
    var incomingTs: String
    var incomingUserId: String
    var earlierTextDigests: [String]?
    var isFromEarlierLaunch = false

    private enum CodingKeys: String, CodingKey {
        case textDigest, incomingTs, incomingUserId, earlierTextDigests
    }

    var textDigests: [String] { (earlierTextDigests ?? []) + [textDigest] }

    static func digest(of text: String) -> String {
        let plain = text.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
        return SHA256.hash(data: Data(plain.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

@MainActor
@Observable
public final class FocusStore {
    public internal(set) var pendingEntries: [FocusPendingEntry] = []
    public internal(set) var isReminderActive = false
    public internal(set) var timerState = FocusTimerState.stopped
    public internal(set) var timerProblem: String?
    public internal(set) var slackProblem: FocusSlackProblem?
    public internal(set) var storageProblem: String?

    @ObservationIgnored public var onReminder: (@MainActor (FocusReminder) -> Void)?
    @ObservationIgnored public var onBackgroundWorkChanged: (@MainActor (Bool) -> Void)?
    @ObservationIgnored public var requestTimerRefresh: (@MainActor () async -> Void)?
    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let dependencies: FocusStoreDependencies
    @ObservationIgnored var focusStartedAt: Date?
    @ObservationIgnored var teamId: String?
    @ObservationIgnored var previousTimerState: FocusTimerState?
    @ObservationIgnored var context: FocusPollContext?
    @ObservationIgnored var pollProblem: FocusSlackProblem?
    @ObservationIgnored var sendsAreBlocked = false
    @ObservationIgnored var sendsInFlight = Set<String>()
    @ObservationIgnored var channelBackoff: [String: Date] = [:]
    @ObservationIgnored var rateLimitedUntil: Date?
    @ObservationIgnored var channelScans: [String: FocusChannelScan] = [:]
    @ObservationIgnored var dismissedThrough: [String: String] = [:]
    @ObservationIgnored var handledChannelIds = Set<String>()
    @ObservationIgnored var attempts: [String: FocusSendAttempt] = [:]
    @ObservationIgnored var isPolling = false
    @ObservationIgnored var isRetryPending = false
    @ObservationIgnored var hasStarted = false
    @ObservationIgnored var isLoaded = false
    @ObservationIgnored var needsBackgroundWork = false
    @ObservationIgnored let supervisor: FeatureSupervisor
    @ObservationIgnored lazy var poller = SupervisedPoller(
        configuration: PollerConfiguration(
            feature: .focus, interval: { [weak self] in self?.currentInterval ?? .seconds(120) }, sleep: dependencies.sleep),
        supervisor: supervisor
    ) { [weak self] in
        await self?.poll()
    }

    public init(settings: AppSettings, dependencies: FocusStoreDependencies) {
        self.settings = settings
        self.dependencies = dependencies
        supervisor = dependencies.supervisor ?? .untracked()
        supervisor.markSupervised(.focus)
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        guard let storage = dependencies.storage else { return }
        let saved: FocusPendingState
        do {
            saved = try storage.load()
        } catch {
            storageProblem = StoredFile.autoReplyLoadMessage(error, path: storage.path)
            return
        }
        pendingEntries = Array(saved.entries.suffix(Self.maximumPendingEntries))
        focusStartedAt = saved.focusStartedAt
        teamId = saved.teamId
        dismissedThrough = saved.dismissedThrough
        handledChannelIds = saved.handledChannelIds
        attempts = saved.attempts.mapValues { attempt in
            var interrupted = attempt
            interrupted.isFromEarlierLaunch = true
            return interrupted
        }
    }

    public var isEnabled: Bool { settings.focusAutoReplyEnabled }

    public var isYieldingToVacation: Bool {
        let calendar = VacationSchedule.calendar(in: dependencies.timeZone)
        return settings.vacation.isActive(at: dependencies.now(), calendar: calendar) && supervisor.isAllowed(.vacation)
    }
    public var isActive: Bool { isEnabled || !pendingEntries.isEmpty }
    public var showsReminder: Bool { isReminderActive && !pendingEntries.isEmpty }

    public var status: FocusStatus {
        if let storageProblem { return .problem(.message(storageProblem)) }
        guard isEnabled else { return .off }
        if let slackProblem { return .problem(slackProblem) }
        return .watching(timerState, timerProblem: timerProblem)
    }

    public func link(for entry: FocusPendingEntry) -> URL? {
        teamId.flatMap { SlackLinkPolicy.channelLink(teamId: $0, channelId: entry.channelId) }
    }

    public func start() {
        guard !hasStarted else { return }
        hasStarted = true
        load()
        if isEnabled, focusStartedAt == nil {
            focusStartedAt = dependencies.now()
            persist()
        }
        reconcile()
    }

    public func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        load()
        guard !enabled || storageProblem == nil else { return }
        settings.focusAutoReplyEnabled = enabled
        resetProblems()
        handledChannelIds.removeAll()
        attempts.removeAll()
        if enabled {
            focusStartedAt = dependencies.now()
            previousTimerState = nil
            Task { await requestTimerRefresh?() }
        } else {
            focusStartedAt = nil
        }
        persist()
        reconcile()
    }

    public func retry() {
        resetProblems()
        isRetryPending = isPolling
        Task { await poll() }
    }

    public func deferReminder() {
        isReminderActive = false
    }

    public func receive(_ reading: TMetricTimerReading) async {
        guard isActive else {
            previousTimerState = nil
            timerState = .stopped
            timerProblem = nil
            return
        }
        switch reading {
        case .unavailable(let message): timerProblem = ControlCharacterSanitizer.singleLine(message)
        case .running(let timer): await apply(FocusTimerState(timer: timer))
        case .stopped: await apply(.stopped)
        }
    }

    private func apply(_ state: FocusTimerState) async {
        timerProblem = nil
        timerState = state
        let event = FocusSwitchDetector.detect(previous: previousTimerState, current: state)
        previousTimerState = state
        if event != nil { await handleSwitch() }
    }

    func resetProblems() {
        slackProblem = nil
        pollProblem = nil
        sendsAreBlocked = false
        rateLimitedUntil = nil
        channelBackoff.removeAll()
        channelScans.removeAll()
        context = nil
    }

    func holdFocusStart() {
        focusStartedAt = dependencies.now()
        persist()
    }

    func persist() {
        guard storageProblem == nil, let storage = dependencies.storage else { return }
        var state = FocusPendingState(focusStartedAt: focusStartedAt, teamId: teamId, entries: pendingEntries)
        state.dismissedThrough = dismissedThrough
        state.handledChannelIds = handledChannelIds
        state.attempts = attempts
        do {
            try storage.save(state)
        } catch {
            storageProblem = StoredFile.autoReplySaveMessage(error, path: storage.path)
        }
    }

    func reconcile() {
        guard hasStarted else { return }
        let needsWork = isActive
        if needsWork {
            poller.start()
        } else {
            poller.stop()
        }
        guard needsWork != needsBackgroundWork else { return }
        needsBackgroundWork = needsWork
        onBackgroundWorkChanged?(needsWork)
    }

    var currentInterval: Duration {
        isEnabled ? dependencies.activeInterval : dependencies.idleInterval
    }
}
