import Foundation
import Testing

@testable import BethCore

@MainActor
struct InsightOverviewTests {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    private func makeInsight(_ kind: InsightKind, key: String, count: Int, minutes: Int?) -> Insight {
        var insight = Insight(
            kind: kind, signalKey: key, title: "Title \(key)",
            evidence: InsightEvidence(count: count, window: DateInterval(start: now - 604_800, end: now), examples: ["one", "two", "three", "four"]),
            createdAt: now)
        insight.estimatedMinutesPerWeek = minutes
        return insight
    }

    @Test func rowsContainNoPercentSign() {
        var first = makeInsight(.createSkill, key: "a", count: 9, minutes: 27)
        first.status = .accepted(InsightAcceptance(acceptedAt: now, countBefore: 9))
        var second = makeInsight(.installApp, key: "b", count: 1, minutes: nil)
        second.relatedInsightId = first.id
        var third = makeInsight(.fixRecurringFailure, key: "c", count: 3, minutes: 15)
        third.status = .verified(InsightOutcome(countBefore: 9, countAfter: 1, window: DateInterval(start: now, duration: 604_800)))
        let all = [first, second, third]
        let overview = InsightOverview(
            rows: all.map { InsightRowModel(insight: $0, all: all) }, lastScanDate: now - 3600, skipped: (4, 2), hasFolders: true, now: now)
        #expect(!overview.allText.isEmpty)
        #expect(overview.allText.allSatisfy { !$0.contains("%") })
    }

    @Test func rowTexts() throws {
        let first = makeInsight(.createSkill, key: "a", count: 9, minutes: 27)
        var second = makeInsight(.installApp, key: "b", count: 1, minutes: nil)
        second.relatedInsightId = first.id
        let row = InsightRowModel(insight: first, all: [first, second])
        #expect(row.evidenceLine == "Seen 9 times in 7 days")
        #expect(row.estimateLine == "~27 min/week, estimate")
        #expect(row.examples.count == 3)
        let related = InsightRowModel(insight: second, all: [first, second])
        #expect(related.estimateLine == nil)
        #expect(related.relatedLine == "Relates to: Title a")
    }

    @Test func headerAndEmptyStates() {
        let none = InsightOverview(rows: [], lastScanDate: nil, skipped: (0, 0), hasFolders: false, now: now)
        #expect(none.emptyState == .noFolders)
        #expect(none.skippedProtectedLine == nil)
        #expect(none.lastScanLine == "Not scanned yet")
        let empty = InsightOverview(rows: [], lastScanDate: now, skipped: (3, 1), hasFolders: true, now: now)
        #expect(empty.emptyState == .nothingToSuggest)
        #expect(empty.skippedProtectedLine == "Skipped 3 protected files")
        #expect(empty.skippedRepositoriesLine == "Skipped 1 repositories that need approval")
    }
}
