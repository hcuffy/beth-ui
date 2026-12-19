import Foundation

enum InsightEvidenceText {
    static func line(_ evidence: InsightEvidence) -> String {
        let days = max(Int((evidence.window.duration / 86_400).rounded()), 1)
        let dayText = days == 1 ? "1 day" : "\(days) days"
        guard evidence.count > 0 else { return "Not used in \(dayText)" }
        let countText = evidence.count == 1 ? "1 time" : "\(evidence.count) times"
        let toolText = evidence.tools.isEmpty ? "" : " across " + InsightSessionTool.names(evidence.tools)
        return "Seen \(countText)\(toolText) in \(dayText)"
    }
}
