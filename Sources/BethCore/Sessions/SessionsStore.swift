import Foundation
import Observation

public struct SessionSources: Sendable {
    public let indexer: SessionIndexer
    public let hookReader: HookEventReader
    public let paths: BethSupportPaths
    public let processDetector: OpenSessionDetector
    public let herdr: HerdrClient?

    public init(
        indexer: SessionIndexer, hookReader: HookEventReader, paths: BethSupportPaths, processDetector: OpenSessionDetector, herdr: HerdrClient?
    ) {
        self.indexer = indexer
        self.hookReader = hookReader
        self.paths = paths
        self.processDetector = processDetector
        self.herdr = herdr
    }
}

public struct SessionsSupervision {
    public var supervisor: FeatureSupervisor?
    public var sleep: @Sendable (Duration) async throws -> Void

    public init(supervisor: FeatureSupervisor? = nil, sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) })
    {
        self.supervisor = supervisor
        self.sleep = sleep
    }
}

@MainActor
@Observable
public final class SessionsStore {
    public static let refreshThrottle: Duration = .milliseconds(500)
    public static let processInterval: Duration = .seconds(10)

    public private(set) var liveSessions: [SessionSnapshot] = []
    public private(set) var history: [SessionSnapshot] = []
    public private(set) var configs: [ConfigDirectory] = []
    public private(set) var counts: [AgentStatus: Int] = [:]
    public private(set) var hasLoaded = false
    public var searchText = ""

    @ObservationIgnored public var onAttention: (@MainActor ([AttentionEvent]) -> Void)?
    @ObservationIgnored let sources: SessionSources
    @ObservationIgnored let now: @Sendable () -> Date
    @ObservationIgnored let stopper: SessionStopper
    @ObservationIgnored var sessions: [IndexedSession] = []
    @ObservationIgnored var hooks = HookStateTable()
    @ObservationIgnored private var herdrAgents: [HerdrAgent] = []
    @ObservationIgnored var processes: [ClaudeProcess]?
    @ObservationIgnored private var requestedConfigPaths = Set<String>()
    @ObservationIgnored private var detector = AttentionTransitionDetector()
    @ObservationIgnored private var watcher: PathChangeWatcher?
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var herdrInterval = PollInterval()
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var monitoring = SessionMonitoring.all
    @ObservationIgnored let supervisor: FeatureSupervisor
    @ObservationIgnored private lazy var processPoller = SupervisedPoller(
        configuration: PollerConfiguration(feature: .sessions, interval: Self.processInterval, sleep: pollSleep),
        supervisor: supervisor
    ) { [weak self] in
        await self?.pollProcesses()
    }
    @ObservationIgnored private lazy var herdrPoller = SupervisedPoller(
        configuration: PollerConfiguration(
            feature: .sessions, interval: { [weak self] in self?.herdrInterval.next ?? PollInterval.normal }, sleep: pollSleep),
        supervisor: supervisor
    ) { [weak self] in
        await self?.pollHerdr()
    }
    @ObservationIgnored private let pollSleep: @Sendable (Duration) async throws -> Void

    public init(
        sources: SessionSources, now: @escaping @Sendable () -> Date = { Date() }, stopper: SessionStopper? = nil,
        supervision: SessionsSupervision = SessionsSupervision()
    ) {
        self.sources = sources
        self.now = now
        self.stopper = stopper ?? SessionStopper(lookup: sources.processDetector)
        supervisor = supervision.supervisor ?? .untracked()
        pollSleep = supervision.sleep
        supervisor.markSupervised(.sessions)
    }

    public var attentionCount: Int { liveSessions.filter { $0.status.needsAttention }.count }
    public var attentionSessions: [SessionSnapshot] { liveSessions.filter { $0.status.needsAttention } }
    public var severity: MenuBarSeverity { MenuBarSeverity(counts: counts) }
    public var herdr: HerdrClient? { monitoring.usesHerdr ? sources.herdr : nil }
    public var isHerdrInstalled: Bool { sources.herdr != nil }

    public var summaryLine: String {
        var parts: [String] = []
        if attentionCount > 0 { parts.append("\(attentionCount) waiting") }
        if let working = counts[.working], working > 0 { parts.append("\(working) working") }
        if parts.isEmpty { return liveSessions.isEmpty ? "No agents running" : "All clear" }
        return parts.joined(separator: " · ")
    }

    public func snapshot(id: String) -> SessionSnapshot? {
        history.first { $0.id == id }
    }

    public func search(_ query: String) -> [SessionSnapshot] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return history }
        return history.filter { snapshot in
            let haystack = [snapshot.title, snapshot.projectName, snapshot.branch, snapshot.configLabel].joined(separator: " ").lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true
        try? HookScript.install(at: sources.paths)
        watcher = PathChangeWatcher { [weak self] in
            Task { @MainActor in self?.requestRefresh() }
        }
        refreshTask = Task { [weak self] in await self?.refreshAll() }
        syncLoops()
    }

    public func stop() {
        isStarted = false
        refreshTask?.cancel()
        refreshTask = nil
        processPoller.stop()
        herdrPoller.stop()
        pendingRefresh?.cancel()
        pendingRefresh = nil
        watcher?.stop()
        watcher = nil
    }

    public func apply(_ monitoring: SessionMonitoring) {
        guard monitoring != self.monitoring else { return }
        self.monitoring = monitoring
        syncLoops()
    }

    private func syncLoops() {
        guard isStarted else { return }
        var didDrop = false
        if monitoring.watchesProcesses {
            processPoller.start()
        } else if processPoller.isRunning {
            processPoller.stop()
            processes = nil
            requestedConfigPaths = []
            didDrop = true
            requestRefresh()
        }
        if monitoring.usesHerdr, sources.herdr != nil {
            if !herdrPoller.isRunning { herdrInterval = PollInterval() }
            herdrPoller.start()
        } else if herdrPoller.isRunning {
            herdrPoller.stop()
            herdrAgents = []
            didDrop = true
        }
        if didDrop { recompute() }
    }

    public func requestRefresh() {
        guard pendingRefresh == nil else { return }
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: SessionsStore.refreshThrottle)
            guard !Task.isCancelled else { return }
            self?.pendingRefresh = nil
            await self?.refreshAll()
        }
    }

    public func refreshAll() async {
        let events = await sources.hookReader.readNewEvents()
        let index = await sources.indexer.refresh(now: now(), runningConfigPaths: (processes ?? []).compactMap(\.configPath))
        hooks.apply(events)
        sessions = index.sessions
        configs = index.configs
        watcher?.update(paths: watchedPaths(for: index.configs))
        recompute()
    }

    private func watchedPaths(for configs: [ConfigDirectory]) -> [String] {
        ([sources.paths.directory] + configs.map { $0.path + "/projects" }).filter { FileManager.default.fileExists(atPath: $0) }
    }

    private func refreshForNewConfigPaths() {
        let known = Set(configs.map(\.path))
        let fresh = Set((processes ?? []).compactMap(\.configPath)).subtracting(known).subtracting(requestedConfigPaths)
        guard !fresh.isEmpty else { return }
        requestedConfigPaths.formUnion(fresh)
        requestRefresh()
    }

    private func pollProcesses() async {
        let detected = await sources.processDetector.detectProcesses(now: now())
        guard !Task.isCancelled else { return }
        processes = detected
        refreshForNewConfigPaths()
        recompute()
    }

    private func pollHerdr() async {
        guard let herdr = sources.herdr else { return }
        do {
            let agents = try await herdr.agents()
            guard !Task.isCancelled else { return }
            herdrAgents = agents
            herdrInterval.record(success: true)
        } catch {
            guard !Task.isCancelled else { return }
            herdrAgents = []
            herdrInterval.record(success: false)
        }
        recompute()
    }

    func recompute() {
        let current = now()
        let openIds = processes.map { OpenSessionMatcher.openIds(processes: $0, sessions: sessions) }
        var input = SessionMergeInput(sessions: sessions, hooks: hooks, herdrAgents: herdrAgents, openIds: openIds, now: current)
        input.processCounts = (processes ?? []).compactMap(\.cwd).reduce(into: [:]) { counts, cwd in counts[cwd, default: 0] += 1 }
        let merged = SessionStatusMerger.merge(input)
        history = merged.sorted { $0.modified > $1.modified }
        liveSessions = merged.filter(\.isLive).sorted { left, right in
            left.status.attentionRank != right.status.attentionRank
                ? left.status.attentionRank < right.status.attentionRank : left.modified > right.modified
        }
        counts = Dictionary(grouping: liveSessions, by: \.status).mapValues(\.count)
        let events = detector.detect(liveSessions, now: current)
        let wasLoaded = hasLoaded
        hasLoaded = true
        if wasLoaded, !events.isEmpty { onAttention?(events) }
    }
}
