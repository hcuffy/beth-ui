import Foundation
import Observation

public enum TaskSourceState: Equatable, Sendable {
    case notConfigured
    case loading
    case loaded(count: Int)
    case failed(message: String)
}

public struct TasksStoreDependencies {
    public var makeClient: @MainActor @Sendable (TaskSource) -> (any TaskClient)?
    public var pollInterval: Duration
    public var now: @Sendable () -> Date
    public var supervisor: FeatureSupervisor?
    public var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    public init(
        makeClient: @escaping @MainActor @Sendable (TaskSource) -> (any TaskClient)?, pollInterval: Duration = .seconds(300),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.makeClient = makeClient
        self.pollInterval = pollInterval
        self.now = now
    }
}

@MainActor
@Observable
public final class TasksStore {
    public private(set) var items: [WorkItem] = []
    public private(set) var sourceStates: [TaskSource: TaskSourceState]
    public private(set) var truncatedCounts: [TaskSource: Int] = [:]
    public private(set) var lastRefresh: Date?
    public private(set) var isRefreshing = false

    @ObservationIgnored public var onNewlyAssigned: (([WorkItem]) -> Void)?
    @ObservationIgnored public var onNewComments: (([WorkItem]) -> Void)?
    @ObservationIgnored public var onItemsChanged: (([WorkItemChange]) -> Void)?
    @ObservationIgnored private var firstSeen: TaskFirstSeenLedger
    @ObservationIgnored let seenStorage: TaskSeenStorage?
    var seenIds: [String: Date] = [:]
    @ObservationIgnored var isLoaded = false
    @ObservationIgnored let dependencies: TasksStoreDependencies
    @ObservationIgnored var refreshWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var itemsBySource: [TaskSource: [WorkItem]] = [:]
    @ObservationIgnored private var reconcilers: [TaskSource: TaskReconciler] = [:]
    public static let incompleteRetention = TaskReconciler.retention
    @ObservationIgnored private var loadedSources: Set<TaskSource> = []
    @ObservationIgnored var viewerCount = 0
    @ObservationIgnored var pollsInBackground = false
    @ObservationIgnored public let supervisor: FeatureSupervisor
    @ObservationIgnored lazy var poller = SupervisedPoller(
        configuration: PollerConfiguration(feature: .tasks, interval: dependencies.pollInterval, sleep: dependencies.sleep),
        supervisor: supervisor
    ) { [weak self] in
        try await self?.refreshOnce()
    }

    public init(dependencies: TasksStoreDependencies, seenStorage: TaskSeenStorage? = nil, firstSeenStorage: TaskFirstSeenStorage? = nil) {
        self.dependencies = dependencies
        supervisor = dependencies.supervisor ?? .untracked()
        supervisor.markSupervised(.tasks)
        firstSeen = TaskFirstSeenLedger(storage: firstSeenStorage)
        self.seenStorage = seenStorage
        sourceStates = Dictionary(uniqueKeysWithValues: TaskSource.allCases.map { ($0, TaskSourceState.notConfigured) })
    }

    public static func filtered(_ items: [WorkItem], matching query: String) -> [WorkItem] {
        let terms = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return items }
        return items.filter { item in
            let haystack =
                ([item.identifier, item.title, item.projectPath ?? "", item.state, item.source.displayName] + item.labels + [item.priority ?? ""])
                .joined(
                    separator: "\n"
                )
                .lowercased()
            return terms.allSatisfy { haystack.contains($0) }
        }
    }

    public func handleWake() {
        poller.wake()
    }

    public func filtered(matching query: String) -> [WorkItem] {
        Self.filtered(orderedItems, matching: query)
    }

    public var orderedItems: [WorkItem] {
        TaskListGrouping.highlightedFirst(items, isHighlighted: needsAttention)
    }

    public var attentionCount: Int {
        items.filter(needsAttention).count
    }

    public func needsAttention(_ item: WorkItem) -> Bool {
        guard let attention = item.attention, !attention.reasons.isEmpty else { return false }
        return attention.notificationIds.contains { seenIds[$0] == nil }
    }

    public func markSeen(_ item: WorkItem) {
        guard needsAttention(item), let attention = item.attention else { return }
        let now = dependencies.now()
        for id in attention.notificationIds where seenIds[id] == nil { seenIds[id] = now }
        seenIds = TaskSeenStorage.pruned(seenIds, now: now)
        try? seenStorage?.save(seenIds, now: now)
    }

    public func markRead(_ item: WorkItem) async -> TaskClientError? {
        await markRead([item])
    }

    public func markRead(_ items: [WorkItem]) async -> TaskClientError? {
        var firstError: TaskClientError?
        var didMarkAny = false
        for item in items {
            guard let client = dependencies.makeClient(item.source) as? any TaskNotificationClient else { continue }
            do {
                try await client.markNotificationsRead(for: item)
                markSeen(item)
                didMarkAny = true
            } catch {
                firstError = firstError ?? error
                if error.stopsFurtherRequests { break }
            }
        }
        if didMarkAny { await refresh() }
        return firstError
    }

    private func newComments(in loaded: [WorkItem], previous: [WorkItem]) -> [WorkItem] {
        let previousIds = Set(previous.flatMap { $0.attention?.commentNotificationIds ?? [] })
        return loaded.filter { item in
            guard let ids = item.attention?.commentNotificationIds else { return false }
            return ids.contains { !previousIds.contains($0) && seenIds[$0] == nil }
        }
    }

    public func refresh() async {
        if supervisor.health(of: .tasks).isFaulted { await supervisor.resume(.tasks) }
        await supervisor.perform(.tasks) { try await self.refreshOnce() }
    }

    func refreshOnce() async throws {
        guard !isRefreshing else { throw OperationSkipped() }
        isRefreshing = true
        defer {
            isRefreshing = false
            resumeRefreshWaiters()
        }
        load()
        let previousStates = sourceStates
        var clients: [TaskSource: any TaskClient] = [:]
        for source in TaskSource.allCases {
            if let client = dependencies.makeClient(source) {
                clients[source] = client
                sourceStates[source] = .loading
            } else {
                sourceStates[source] = .notConfigured
                itemsBySource[source] = nil
                loadedSources.remove(source)
                truncatedCounts[source] = nil
            }
        }
        let results = await Self.load(clients)
        guard !Task.isCancelled else {
            for source in clients.keys { sourceStates[source] = previousStates[source] }
            throw CancellationError()
        }
        var fresh: [WorkItem] = []
        var commented: [WorkItem] = []
        var changes: [WorkItemChange] = []
        var failures: [TaskClientError] = []
        for source in TaskSource.allCases {
            guard let result = results[source] else { continue }
            switch result {
            case .success(let fetchResult):
                let previous = itemsBySource[source] ?? []
                let isIncomplete = fetchResult.isTruncated || fetchResult.partialFailure != nil
                let fetchedAt = dependencies.now()
                let fetched = reconcilers[source, default: TaskReconciler()].reconcile(fetchResult, previous: previous, at: fetchedAt)
                let loaded = firstSeen.stamp(fetched, from: source, at: fetchedAt)
                let previousIds = Set(previous.map(\.id))
                if loadedSources.contains(source) {
                    let sourceChanges = Self.changes(from: previous, to: loaded)
                    if isIncomplete {
                        changes += sourceChanges.filter { $0.previous != nil }
                    } else {
                        let added = loaded.filter { !previousIds.contains($0.id) }
                        fresh += added
                        changes += sourceChanges
                        let addedIds = Set(added.map(\.id))
                        commented += newComments(in: loaded, previous: previous).filter { !addedIds.contains($0.id) }
                    }
                }
                itemsBySource[source] = loaded
                loadedSources.insert(source)
                truncatedCounts[source] = fetchResult.isTruncated ? loaded.count : nil
                if let partialFailure = fetchResult.partialFailure {
                    sourceStates[source] = .failed(message: partialFailure.message)
                } else {
                    sourceStates[source] = .loaded(count: loaded.count)
                }
            case .failure(let error):
                sourceStates[source] = .failed(message: error.message)
                failures.append(error)
            }
        }
        items = itemsBySource.values.flatMap { $0 }.sorted { ($0.updatedAt, $1.id) > ($1.updatedAt, $0.id) }
        let currentIds = Set(items.map(\.id))
        for source in reconcilers.keys { reconcilers[source]?.prune(keeping: currentIds) }
        lastRefresh = dependencies.now()
        if !changes.isEmpty { onItemsChanged?(changes) }
        if !fresh.isEmpty { onNewlyAssigned?(fresh.sorted { ($0.updatedAt, $1.id) > ($1.updatedAt, $0.id) }) }
        if !commented.isEmpty { onNewComments?(commented.sorted { ($0.updatedAt, $1.id) > ($1.updatedAt, $0.id) }) }
        if let failure = failures.first, failures.count == results.count { throw failure }
    }

    private nonisolated static func changes(from previous: [WorkItem], to loaded: [WorkItem]) -> [WorkItemChange] {
        let previousById = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return loaded.map { WorkItemChange(previous: previousById[$0.id], current: $0) }
    }

    private nonisolated static func load(_ clients: [TaskSource: any TaskClient]) async -> [TaskSource: Result<TaskFetchResult, TaskClientError>] {
        await withTaskGroup(of: (TaskSource, Result<TaskFetchResult, TaskClientError>).self) { group in
            for (source, client) in clients {
                group.addTask { (source, await Self.fetch(client)) }
            }
            var results: [TaskSource: Result<TaskFetchResult, TaskClientError>] = [:]
            for await (source, result) in group { results[source] = result }
            return results
        }
    }

    private nonisolated static func fetch(_ client: any TaskClient) async -> Result<TaskFetchResult, TaskClientError> {
        do {
            return .success(try await client.fetchAssigned())
        } catch {
            return .failure(error)
        }
    }
}
