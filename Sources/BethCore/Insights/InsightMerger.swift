import Foundation

enum InsightMerger {
    static let followUpDelay: TimeInterval = 7 * 24 * 3600

    static func merge(existing: [Insight], scanned: [Insight], now: Date) -> [Insight] {
        let existingById = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var merged: [String: Insight] = [:]
        for insight in existing where insight.status != .new {
            merged[insight.id] = insight
        }
        for fresh in scanned {
            guard var current = existingById[fresh.id] else {
                merged[fresh.id] = fresh
                continue
            }
            current.title = fresh.title
            current.evidence = fresh.evidence
            current.estimatedMinutesPerWeek = fresh.estimatedMinutesPerWeek
            current.relatedInsightId = fresh.relatedInsightId
            current.lastSeenAt = now
            merged[fresh.id] = current
        }
        return merged.values.sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.id < $1.id }
    }
}
