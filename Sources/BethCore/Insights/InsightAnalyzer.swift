import Foundation

struct InsightAnalysis: Sendable {
    var insights: [Insight]
    var occurrences: [String: [Date]]
}

enum InsightAnalyzer {
    static func analyze(_ input: InsightAnalysisInput) -> InsightAnalysis {
        var output = InsightSignalOutput()
        output.append(InsightPromptSignals.detect(input: input))
        output.append(InsightSkillSignals.detect(input: input))
        output.append(InsightFailureSignals.detect(input: input))
        output = InsightScenarioDeduplicator.merge(output, scenarios: InsightScenarioSignals.detect(input: input))
        let insights = output.insights.sorted { $0.id < $1.id }
        let wanted = Set(insights.map(\.signalKey)).union(input.trackedKeys)
        var occurrences: [String: [Date]] = [:]
        for key in wanted { occurrences[key] = (output.occurrences[key] ?? []).sorted() }
        return InsightAnalysis(insights: insights, occurrences: occurrences)
    }
}
