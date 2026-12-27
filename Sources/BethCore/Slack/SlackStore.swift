import Foundation
import Observation

public struct SlackStoreDependencies {
    public var makeClient: @MainActor @Sendable () -> (any SlackReading)?
    public var pollInterval: Duration
    public var now: @Sendable () -> Date
    public var supervisor: FeatureSupervisor?
    public var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    public init(
        makeClient: @escaping @MainActor @Sendable () -> (any SlackReading)?, pollInterval: Duration = .seconds(120),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.makeClient = makeClient
        self.pollInterval = pollInterval
        self.now = now
    }
}

@MainActor
@Observable
public final class SlackStore {
    private var storedConversations: [SlackUnreadConversation] = []
    private var storedMentions: [SlackMention] = []
    public private(set) var problems: [String] = []
    public internal(set) var readMarkNotice: String?
    public private(set) var state = SlackState.notConfigured
    public private(set) var lastRefresh: Date?
    public private(set) var isRefreshing = false

    @ObservationIgnored public var onNewMessages: (([SlackNewMessage]) -> Void)?
    @ObservationIgnored let dependencies: SlackStoreDependencies
    @ObservationIgnored var refreshWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private let seenStorage: SlackSeenStorage?
    private var seen: [String: SlackSeenEntry] = [:]
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var loadedSnapshot: SlackSnapshot?
    @ObservationIgnored private var viewerCount = 0
    @ObservationIgnored private var pollsInBackground = false
    @ObservationIgnored public let supervisor: FeatureSupervisor
    @ObservationIgnored private lazy var poller = SupervisedPoller(
        configuration: PollerConfiguration(feature: .slack, interval: dependencies.pollInterval, sleep: dependencies.sleep),
        supervisor: supervisor
    ) { [weak self] in
        try await self?.refreshOnce()
    }

    public init(dependencies: SlackStoreDependencies, seenStorage: SlackSeenStorage? = nil) {
        self.dependencies = dependencies
        self.seenStorage = seenStorage
        supervisor = dependencies.supervisor ?? .untracked()
        supervisor.markSupervised(.slack)
    }

    public var conversations: [SlackUnreadConversation] {
        isFaulted ? [] : storedConversations
    }

    public var mentions: [SlackMention] {
        isFaulted ? [] : storedMentions
    }

    private var isFaulted: Bool {
        supervisor.health(of: .slack).isFaulted || supervisor.isProbing(.slack)
    }

    public func handleWake() {
        poller.wake()
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        seen = seenStorage?.load(now: dependencies.now()) ?? [:]
    }

    public var unreadMentions: [SlackMention] {
        mentions.filter(isUnread)
    }

    public var totalUnread: Int {
        conversations.reduce(0) { $0 + $1.unreadCount } + unreadMentions.count
    }

    public var latestItems: [SlackItem] {
        let items = conversations.map(SlackItem.conversation) + unreadMentions.map(SlackItem.mention)
        return items.sorted { ($0.date, $0.id) > ($1.date, $1.id) }
    }

    public func item(id: String?) -> SlackItem? {
        guard let id else { return nil }
        return latestItems.first { $0.id == id } ?? mentions.first { $0.id == id }.map(SlackItem.mention)
    }

    public func isUnread(_ mention: SlackMention) -> Bool {
        let cutoff = dependencies.now().addingTimeInterval(-SlackSeenStorage.retention)
        guard mention.date >= cutoff else { return false }
        guard let entry = seen[mention.channelId] else { return true }
        return SlackTimestamp.value(mention.timestamp) > SlackTimestamp.value(entry.timestamp)
    }

    public func markSeen(_ mention: SlackMention) {
        load()
        guard isUnread(mention) else { return }
        let now = dependencies.now()
        seen[mention.channelId] = SlackSeenEntry(timestamp: mention.timestamp, recordedAt: now)
        seen = SlackSeenStorage.pruned(seen, now: now)
        try? seenStorage?.save(seen, now: now)
    }

    public func refresh() async {
        if supervisor.health(of: .slack).isFaulted { await supervisor.resume(.slack) }
        await supervisor.perform(.slack) { try await self.refreshOnce() }
    }

    public func refreshOnce() async throws {
        guard !isRefreshing else { throw OperationSkipped() }
        isRefreshing = true
        defer {
            isRefreshing = false
            resumeRefreshWaiters()
        }
        load()
        guard let client = dependencies.makeClient() else {
            state = .notConfigured
            storedConversations = []
            storedMentions = []
            problems = []
            loadedSnapshot = nil
            return
        }
        let previousState = state
        state = .loading
        do {
            apply(try await client.snapshot())
        } catch {
            guard !Task.isCancelled else {
                state = previousState
                throw CancellationError()
            }
            state = .failed(message: error.message)
            throw error
        }
    }

    private func apply(_ snapshot: SlackSnapshot) {
        let unread = snapshot.mentions.filter(isUnread)
        let changes = SlackChanges.newMessages(conversations: snapshot.conversations, mentions: unread, previous: loadedSnapshot)
        loadedSnapshot = snapshot
        storedConversations = snapshot.conversations
        storedMentions = snapshot.mentions
        problems = snapshot.problems
        state = .loaded
        lastRefresh = dependencies.now()
        if !changes.isEmpty { onNewMessages?(changes) }
    }

    public func viewerAppeared() {
        viewerCount += 1
        guard viewerCount == 1 else { return }
        startPolling()
    }

    public func viewerDisappeared() {
        viewerCount = max(0, viewerCount - 1)
        guard viewerCount == 0, !pollsInBackground else { return }
        poller.stop()
    }

    public func startBackgroundPolling() {
        guard !pollsInBackground else { return }
        pollsInBackground = true
        startPolling()
    }

    public func stopBackgroundPolling() {
        pollsInBackground = false
        guard viewerCount == 0 else { return }
        poller.stop()
    }

    private func startPolling() {
        guard supervisor.health(of: .slack) == .running else {
            poller.start()
            return
        }
        poller.restart()
    }
}
