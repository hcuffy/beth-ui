import Foundation
import Observation

public struct SlackStoreDependencies {
    public var makeClient: @MainActor @Sendable () -> (any SlackReading)?
    public var pollInterval: Duration
    public var now: @Sendable () -> Date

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
    public private(set) var conversations: [SlackUnreadConversation] = []
    public private(set) var mentions: [SlackMention] = []
    public private(set) var problems: [String] = []
    public internal(set) var readMarkNotice: String?
    public private(set) var state = SlackState.notConfigured
    public private(set) var lastRefresh: Date?
    public private(set) var isRefreshing = false

    @ObservationIgnored public var onNewMessages: (([SlackNewMessage]) -> Void)?
    @ObservationIgnored let dependencies: SlackStoreDependencies
    @ObservationIgnored private let seenStorage: SlackSeenStorage?
    private var seen: [String: SlackSeenEntry] = [:]
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var loadedSnapshot: SlackSnapshot?
    @ObservationIgnored private var viewerCount = 0
    @ObservationIgnored private var pollsInBackground = false
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    public init(dependencies: SlackStoreDependencies, seenStorage: SlackSeenStorage? = nil) {
        self.dependencies = dependencies
        self.seenStorage = seenStorage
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
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        load()
        guard let client = dependencies.makeClient() else {
            state = .notConfigured
            conversations = []
            mentions = []
            problems = []
            loadedSnapshot = nil
            return
        }
        state = .loading
        do {
            apply(try await client.snapshot())
        } catch {
            state = .failed(message: error.message)
        }
    }

    private func apply(_ snapshot: SlackSnapshot) {
        let unread = snapshot.mentions.filter(isUnread)
        let changes = SlackChanges.newMessages(conversations: snapshot.conversations, mentions: unread, previous: loadedSnapshot)
        loadedSnapshot = snapshot
        conversations = snapshot.conversations
        mentions = snapshot.mentions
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
        pollTask?.cancel()
        pollTask = nil
    }

    public func startBackgroundPolling() {
        guard !pollsInBackground else { return }
        pollsInBackground = true
        startPolling()
    }

    public func stopBackgroundPolling() {
        pollsInBackground = false
        guard viewerCount == 0 else { return }
        pollTask?.cancel()
        pollTask = nil
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self, interval = dependencies.pollInterval] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: interval)
            }
        }
    }
}
