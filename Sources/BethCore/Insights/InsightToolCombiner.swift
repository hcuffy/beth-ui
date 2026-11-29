import Foundation

enum InsightToolCombiner {
    static func combine(_ insights: [Insight], installed: InsightInstalledTools, now: Date) -> [Insight] {
        let input = InsightAnalysisInput(now: now, skills: nil, sessions: nil)
        var result: [Insight] = []
        var extras: [Insight] = []
        for var insight in insights {
            guard insight.kind != .installApp, let category = InsightToolCatalog.category(forSignalKey: insight.signalKey),
                let tool = InsightToolCatalog.tool(for: category)
            else {
                result.append(insight)
                continue
            }
            if tool.isInstalled(installed) {
                let note = "You have \(tool.displayName)"
                if !insight.evidence.examples.contains(note) {
                    insight.evidence.examples = Array(insight.evidence.examples.prefix(2)) + [note]
                }
            } else {
                extras.append(installInsight(tool: tool, source: insight, input: input))
            }
            result.append(insight)
        }
        return result + extras
    }

    private static func installInsight(tool: InsightTool, source: Insight, input: InsightAnalysisInput) -> Insight {
        let days = max(1, Int((source.evidence.window.duration / InsightAnalysisInput.day).rounded()))
        let draft = InsightDraft(
            kind: .installApp, key: InsightKeys.make("install-app", "\(tool.displayName) \(source.id)"), title: "Install \(tool.displayName)",
            count: source.evidence.count, windowDays: days, examples: ["Would help with: \(source.title)"])
        var insight = input.insight(from: draft)
        insight.relatedInsightId = source.id
        return insight
    }
}
