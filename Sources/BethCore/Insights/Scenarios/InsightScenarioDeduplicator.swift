import Foundation

enum InsightScenarioDeduplicator {
    static let overlapThreshold = 0.7
    private static let priority: [InsightKind] = [.recurringCorrection, .periodicCheck, .repeatedWorkflow]

    static func reduce(_ insights: [Insight]) -> [Insight] {
        var kept: [Insight] = []
        var keptSets: [Set<String>] = []
        let ordered = insights.sorted { rank($0.kind) != rank($1.kind) ? rank($0.kind) < rank($1.kind) : $0.signalKey < $1.signalKey }
        for insight in ordered {
            let sets = tokenSets(of: insight)
            let isDuplicate = sets.contains { set in
                keptSets.contains { InsightScenarioWords.overlap($0, set) >= overlapThreshold }
            }
            guard !isDuplicate else { continue }
            kept.append(insight)
            keptSets.append(contentsOf: sets)
        }
        return kept
    }

    static func merge(_ output: InsightSignalOutput, scenarios: InsightSignalOutput) -> InsightSignalOutput {
        let scenarioSets = scenarios.insights.flatMap(tokenSets(of:))
        let guardrailSuffixes = Set(scenarios.insights.filter { $0.kind == .failureGuardrail }.map { suffix($0.signalKey) })
        var result = output
        result.insights = output.insights.filter { insight in
            if insight.kind == .createSkill {
                let sets = tokenSets(of: insight)
                return !sets.contains { set in scenarioSets.contains { InsightScenarioWords.overlap($0, set) >= overlapThreshold } }
            }
            if insight.kind == .fixRecurringFailure, insight.signalKey.hasPrefix("failure: ") {
                return !guardrailSuffixes.contains(suffix(insight.signalKey))
            }
            return true
        }
        result.append(scenarios)
        return result
    }

    private static func rank(_ kind: InsightKind) -> Int {
        priority.firstIndex(of: kind) ?? priority.count
    }

    private static func suffix(_ key: String) -> String {
        String(key.drop { $0 != ":" }.dropFirst(2))
    }

    private static func tokenSets(of insight: Insight) -> [Set<String>] {
        let prefix: String
        switch insight.kind {
        case .recurringCorrection, .periodicCheck, .repeatedWorkflow:
            prefix = String(insight.signalKey.prefix { $0 != ":" })
        case .createSkill where insight.signalKey.hasPrefix("prompt: "):
            prefix = "prompt"
        default:
            return []
        }
        return InsightScenarioWords.steps(ofKey: insight.signalKey, prefix: prefix).map(InsightScenarioWords.tokens)
    }
}
