import Foundation

struct TaskReconciler {
    static let retention: TimeInterval = 60 * 60

    private var lastFetchedAt: [String: Date] = [:]
    private var lastNotificationsAt: Date?

    mutating func reconcile(_ result: TaskFetchResult, previous: [WorkItem], at date: Date) -> [WorkItem] {
        let isIncomplete = result.isTruncated || result.partialFailure != nil
        let canCarryNotifications = result.notificationsFailed && isRecent(lastNotificationsAt, at: date)
        if !result.notificationsFailed { lastNotificationsAt = date }
        let fetchedIds = Set(result.items.map(\.id))
        let missing = previous.filter { item in
            guard !fetchedIds.contains(item.id) else { return false }
            if isIncomplete, isRecent(lastFetchedAt[item.id], at: date) { return true }
            return canCarryNotifications && item.kind == .notification
        }
        let items = canCarryNotifications ? carryingAttention(result.items, from: previous) : result.items
        for item in result.items { lastFetchedAt[item.id] = date }
        return items + missing
    }

    mutating func prune(keeping ids: Set<String>) {
        lastFetchedAt = lastFetchedAt.filter { ids.contains($0.key) }
    }

    private func isRecent(_ moment: Date?, at date: Date) -> Bool {
        guard let moment else { return false }
        return date.timeIntervalSince(moment) <= Self.retention
    }

    private func carryingAttention(_ items: [WorkItem], from previous: [WorkItem]) -> [WorkItem] {
        let attentionById = Dictionary(previous.compactMap { item in item.attention.map { (item.id, $0) } }, uniquingKeysWith: { first, _ in first })
        return items.map { item in
            guard item.attention == nil, let attention = attentionById[item.id] else { return item }
            var copy = item
            copy.attention = attention
            return copy
        }
    }
}
