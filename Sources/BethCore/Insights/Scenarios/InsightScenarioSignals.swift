import Foundation

enum InsightScenarioSignals {
    static let windowDays = 30
    private static let detectors: [any InsightScenarioDetector.Type] = [
        InsightCorrectionSignals.self, InsightGuardrailSignals.self, InsightPeriodicCheckSignals.self, InsightRepeatedWorkflowSignals.self,
    ]

    static func detect(input: InsightAnalysisInput) -> InsightSignalOutput {
        var output = InsightSignalOutput()
        for detector in detectors {
            for candidate in detector.candidates(input: input) {
                let matches = detector.matches(key: candidate.key, input: input)
                output.occurrences[candidate.key] = matches.map(\.date)
                guard detector.qualifies(matches) else { continue }
                let draft = InsightDraft(
                    kind: detector.kind, key: candidate.key, title: candidate.title, count: matches.count, windowDays: windowDays,
                    examples: detector.examples(for: matches, candidate: candidate), tools: matches.map(\.tool))
                output.insights.append(input.insight(from: draft))
            }
            let prefix = detector.keyPrefix + ": "
            for tracked in input.trackedKeys where tracked.hasPrefix(prefix) && output.occurrences[tracked] == nil {
                output.occurrences[tracked] = detector.matches(key: tracked, input: input).map(\.date)
            }
        }
        output.insights = InsightScenarioDeduplicator.reduce(output.insights)
        return output
    }
}
