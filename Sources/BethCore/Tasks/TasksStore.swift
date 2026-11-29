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
    public private(set) var lastRefresh: Date?
    public private(set) var isRefreshing = false

    @ObservationIgnored public var onNewlyAssigned: (([WorkItem]) -> Void)?
    @ObservationIgnored public var onNewComments: (([WorkItem]) -> Void)?
    @ObservationIgnored private let seenStorage: TaskSeenStorage?
    private var seenIds: [String: Date] = [:]
    @ObservationIgnored private let dependencies: TasksStoreDependencies
    @ObservationIgnored private var itemsBySource: [TaskSource: [WorkItem]] = [:]
    @ObservationIgnored private var loadedSources: Set<TaskSource> = []
    @ObservationIgnored private var viewerCount = 0
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    public init(dependencies: TasksStoreDependencies, seenStorage: TaskSeenStorage? = nil) {
        self.dependencies = dependencies
        self.seenStorage = seenStorage
        seenIds = seenStorage?.load(now: dependencies.now()) ?? [:]
        sourceStates = Dictionary(uniqueKeysWithValues: TaskSource.allCases.map { ($0, TaskSourceState.notConfigured) })
    }

    public static func filtered(_ items: [WorkItem], matching query: String) -> [WorkItem] {
        let terms = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return items }
        return items.filter { item in
            let haystack = ([item.identifier, item.title, item.projectPath ?? "", item.state, item.source.displayName] + item.labels).joined(
                separator: "\n"
            )
            .lowercased()
            return terms.allSatisfy { haystack.contains($0) }
        }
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
        guard let client = dependencies.makeClient(item.source) as? any TaskNotificationClient else { return nil }
        do {
            try await client.markNotificationsRead(for: item)
        } catch {
            return error
        }
        markSeen(item)
        await refresh()
        return nil
    }

    private func newComments(in loaded: [WorkItem], previous: [WorkItem]) -> [WorkItem] {
        let previousIds = Set(previous.flatMap { $0.attention?.commentNotificationIds ?? [] })
        return loaded.filter { item in
            guard let ids = item.attention?.commentNotificationIds else { return false }
            return ids.contains { !previousIds.contains($0) && seenIds[$0] == nil }
        }
    }

    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        var clients: [TaskSource: any TaskClient] = [:]
        for source in TaskSource.allCases {
            if let client = dependencies.makeClient(source) {
                clients[source] = client
                sourceStates[source] = .loading
            } else {
                sourceStates[source] = .notConfigured
                itemsBySource[source] = nil
                loadedSources.remove(source)
            }
        }
        let results = await Self.load(clients)
        var fresh: [WorkItem] = []
        var commented: [WorkItem] = []
        for source in TaskSource.allCases {
            guard let result = results[source] else { continue }
            switch result {
            case .success(let loaded):
                let previousIds = Set((itemsBySource[source] ?? []).map(\.id))
                if loadedSources.contains(source) {
                    let added = loaded.filter { !previousIds.contains($0.id) }
                    fresh += added
                    let addedIds = Set(added.map(\.id))
                    commented += newComments(in: loaded, previous: itemsBySource[source] ?? []).filter { !addedIds.contains($0.id) }
                }
                itemsBySource[source] = loaded
                loadedSources.insert(source)
                sourceStates[source] = .loaded(count: loaded.count)
            case .failure(let error):
                sourceStates[source] = .failed(message: error.message)
            }
        }
        items = itemsBySource.values.flatMap { $0 }.sorted { ($0.updatedAt, $1.id) > ($1.updatedAt, $0.id) }
        lastRefresh = dependencies.now()
        if !fresh.isEmpty { onNewlyAssigned?(fresh.sorted { ($0.updatedAt, $1.id) > ($1.updatedAt, $0.id) }) }
        if !commented.isEmpty { onNewComments?(commented.sorted { ($0.updatedAt, $1.id) > ($1.updatedAt, $0.id) }) }
    }

    public func viewerAppeared() {
        viewerCount += 1
        guard viewerCount == 1 else { return }
        pollTask = Task { [weak self, interval = dependencies.pollInterval] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: interval)
            }
        }
    }

    public func viewerDisappeared() {
        viewerCount = max(0, viewerCount - 1)
        guard viewerCount == 0 else { return }
        pollTask?.cancel()
        pollTask = nil
    }

    private nonisolated static func load(_ clients: [TaskSource: any TaskClient]) async -> [TaskSource: Result<[WorkItem], TaskClientError>] {
        await withTaskGroup(of: (TaskSource, Result<[WorkItem], TaskClientError>).self) { group in
            for (source, client) in clients {
                group.addTask { (source, await Self.fetch(client)) }
            }
            var results: [TaskSource: Result<[WorkItem], TaskClientError>] = [:]
            for await (source, result) in group { results[source] = result }
            return results
        }
    }

    private nonisolated static func fetch(_ client: any TaskClient) async -> Result<[WorkItem], TaskClientError> {
        do {
            return .success(try await client.assignedItems())
        } catch {
            return .failure(error)
        }
    }
}
