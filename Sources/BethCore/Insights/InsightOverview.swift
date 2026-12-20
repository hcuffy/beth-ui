import Foundation

public struct InsightRowModel: Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var kindTitle: String
    public var scenarioBadge: String?
    public var evidenceLine: String
    public var estimateLine: String?
    public var statusLine: String?
    public var relatedLine: String?
    public var examples: [String]
    public var canMarkDone: Bool
    public var canSend: Bool

    public init(insight: Insight, all: [Insight]) {
        id = insight.id
        title = insight.title
        kindTitle = insight.kind.title
        scenarioBadge = insight.kind.scenarioCategory
        evidenceLine = Self.evidenceLine(insight.evidence)
        estimateLine = insight.estimatedMinutesPerWeek.map { "~\($0) min/week, estimate" }
        examples = Array(insight.evidence.examples.prefix(3))
        relatedLine = insight.relatedInsightId.flatMap { related in all.first { $0.id == related } }.map { "Relates to: \($0.title)" }
        canSend = InsightPrompt.isAllowed(insight)
        switch insight.status {
        case .accepted(let acceptance):
            statusLine = "Checking again on \(InsightFollowUp.checkDate(for: acceptance).formatted(date: .abbreviated, time: .omitted))"
            canMarkDone = false
        case .verified(let outcome):
            statusLine = InsightFollowUp.outcomeText(outcome)
            canMarkDone = false
        case .new, .dismissed:
            statusLine = nil
            canMarkDone = true
        }
    }

    static func evidenceLine(_ evidence: InsightEvidence) -> String {
        InsightEvidenceText.line(evidence)
    }
}

public enum InsightEmptyState: Equatable, Sendable {
    case noFolders
    case nothingToSuggest
}

public struct InsightOverview: Equatable, Sendable {
    public var rows: [InsightRowModel]
    public var lastScanLine: String
    public var skippedProtectedLine: String?
    public var skippedRepositoriesLine: String?
    public var emptyState: InsightEmptyState?
    public var unreadableLine: String?

    public init(rows: [InsightRowModel], lastScanDate: Date?, skipped: (protected: Int, repositories: Int), hasFolders: Bool, now: Date) {
        self.rows = rows
        if let lastScanDate {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            lastScanLine = "Last scan \(formatter.localizedString(for: lastScanDate, relativeTo: now))"
        } else {
            lastScanLine = "Not scanned yet"
        }
        skippedProtectedLine = skipped.protected > 0 ? "Skipped \(skipped.protected) protected files" : nil
        skippedRepositoriesLine = skipped.repositories > 0 ? "Skipped \(skipped.repositories) repositories that need approval" : nil
        emptyState = rows.isEmpty ? (hasFolders ? .nothingToSuggest : .noFolders) : nil
    }

    public var allText: [String] {
        rows.flatMap {
            [$0.title, $0.kindTitle, $0.scenarioBadge, $0.evidenceLine, $0.estimateLine, $0.statusLine, $0.relatedLine].compactMap { $0 }
                + $0.examples
        }
            + [lastScanLine, skippedProtectedLine, skippedRepositoriesLine, unreadableLine].compactMap { $0 }
    }
}

extension InsightStore {
    public func overview(now: Date = Date()) -> InsightOverview {
        let sorted = sortedInsights
        var overview = InsightOverview(
            rows: sorted.map { InsightRowModel(insight: $0, all: insights) }, lastScanDate: lastScanDate,
            skipped: (skippedProtectedCount, skippedRepositoryCount), hasFolders: hasFolders, now: now)
        overview.unreadableLine = unreadableSources.isEmpty ? nil : "Could not read: " + unreadableSources.joined(separator: ", ")
        return overview
    }
}
