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
    @ObservationIgnored private let sources: SessionSources
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var sessions: [IndexedSession] = []
    @ObservationIgnored private var hooks = HookStateTable()
    @ObservationIgnored private var herdrAgents: [HerdrAgent] = []
    @ObservationIgnored private var processes: [ClaudeProcess]?
    @ObservationIgnored private var detector = AttentionTransitionDetector()
    @ObservationIgnored private var watcher: PathChangeWatcher?
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?
    @ObservationIgnored private var loops: [Task<Void, Never>] = []

    public init(sources: SessionSources, now: @escaping @Sendable () -> Date = { Date() }) {
        self.sources = sources
        self.now = now
    }

    public var attentionCount: Int { liveSessions.filter { $0.status.needsAttention }.count }
    public var attentionSessions: [SessionSnapshot] { liveSessions.filter { $0.status.needsAttention } }
    public var severity: MenuBarSeverity { MenuBarSeverity(counts: counts) }
    public var herdr: HerdrClient? { sources.herdr }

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
        guard loops.isEmpty else { return }
        try? HookScript.install(at: sources.paths)
        watcher = PathChangeWatcher { [weak self] in
            Task { @MainActor in self?.requestRefresh() }
        }
        loops = [
            Task { [weak self] in await self?.refreshAll() },
            Task { [weak self] in await self?.runProcessLoop() },
            Task { [weak self] in await self?.runHerdrLoop() },
        ]
    }

    public func stop() {
        loops.forEach { $0.cancel() }
        loops = []
        pendingRefresh?.cancel()
        pendingRefresh = nil
        watcher?.stop()
        watcher = nil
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
        let index = await sources.indexer.refresh(now: now())
        hooks.apply(events)
        sessions = index.sessions
        configs = index.configs
        watcher?.update(paths: watchedPaths(for: index.configs))
        recompute()
    }

    private func watchedPaths(for configs: [ConfigDirectory]) -> [String] {
        ([sources.paths.directory] + configs.map { $0.path + "/projects" }).filter { FileManager.default.fileExists(atPath: $0) }
    }

    private func runProcessLoop() async {
        while !Task.isCancelled {
            processes = await sources.processDetector.detectProcesses(now: now())
            recompute()
            try? await Task.sleep(for: SessionsStore.processInterval)
        }
    }

    private func runHerdrLoop() async {
        guard let herdr = sources.herdr else { return }
        var interval = PollInterval()
        while !Task.isCancelled {
            do {
                herdrAgents = try await herdr.agents()
                interval.record(success: true)
            } catch {
                herdrAgents = []
                interval.record(success: false)
            }
            recompute()
            try? await Task.sleep(for: interval.next)
        }
    }

    private func recompute() {
        let current = now()
        let openIds = processes.map { OpenSessionMatcher.openIds(processes: $0, sessions: sessions) }
        let merged = SessionStatusMerger.merge(
            SessionMergeInput(sessions: sessions, hooks: hooks, herdrAgents: herdrAgents, openIds: openIds, now: current))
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
