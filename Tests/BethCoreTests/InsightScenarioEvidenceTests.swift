import Foundation
import Testing

@testable import BethCore

struct InsightScenarioEvidenceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeInsight(kind: InsightKind, tools: [InsightSessionTool], count: Int = 7) -> Insight {
        var evidence = InsightEvidence(count: count, window: DateInterval(start: now - 30 * 86_400, end: now), examples: ["avoid force unwrap"])
        evidence.tools = tools
        var insight = Insight(kind: kind, signalKey: "key \(kind.rawValue)", title: "Title", evidence: evidence, createdAt: now)
        insight.estimatedMinutesPerWeek = InsightEstimate.minutesPerWeek(count: count, window: 30 * 86_400, kind: kind)
        return insight
    }

    @Test func evidenceNamesTheToolsItCameFrom() {
        let two = makeInsight(kind: .repeatedWorkflow, tools: [.t3Code, .claudeCode])
        #expect(InsightEvidenceText.line(two.evidence) == "Seen 7 times across Claude Code and T3 Code in 30 days")
        let three = makeInsight(kind: .repeatedWorkflow, tools: [.codex, .claudeCode, .cursor, .claudeCode])
        #expect(InsightEvidenceText.line(three.evidence) == "Seen 7 times across Claude Code, Cursor and Codex in 30 days")
        let single = makeInsight(kind: .periodicCheck, tools: [.cursor], count: 1)
        #expect(InsightEvidenceText.line(single.evidence) == "Seen 1 time across Cursor in 30 days")
        let legacy = makeInsight(kind: .createSkill, tools: [])
        #expect(InsightEvidenceText.line(legacy.evidence) == "Seen 7 times in 30 days")
    }

    @Test func rowModelShowsBadgeToolsAndEstimateWithoutPercentages() throws {
        for kind in InsightKind.allCases where kind.scenarioCategory != nil {
            let insight = makeInsight(kind: kind, tools: [.claudeCode, .t3Code])
            let row = InsightRowModel(insight: insight, all: [insight])
            #expect(row.scenarioBadge == kind.scenarioCategory)
            #expect(row.evidenceLine.contains("Claude Code and T3 Code"))
            #expect(try #require(row.estimateLine).hasSuffix("min/week, estimate"))
            #expect(row.canMarkDone && row.canSend)
            let overview = InsightOverview(rows: [row], lastScanDate: nil, skipped: (0, 0), hasFolders: true, now: now)
            #expect(!overview.allText.joined(separator: "\n").contains("%"))
        }
    }

    @Test func existingKindsHaveNoScenarioBadge() {
        let insight = makeInsight(kind: .createSkill, tools: [])
        #expect(InsightRowModel(insight: insight, all: []).scenarioBadge == nil)
    }

    @Test func estimateComesOnlyFromTheDocumentedTable() {
        let window = 30.0 * 86_400
        for kind in InsightKind.allCases where kind.scenarioCategory != nil {
            #expect(InsightEstimate.defaultMinutesPerOccurrence[kind] != nil)
        }
        #expect(InsightEstimate.minutesPerWeek(count: 7, window: window, kind: .periodicCheck) == 13)
        #expect(InsightEstimate.minutesPerWeek(count: 0, window: window, kind: .periodicCheck) == nil)
        #expect(InsightEstimate.minutesPerWeek(count: 7, window: window, kind: .removeSkill) == nil)
    }

    @Test func promptIsTailoredPerScenarioAndMentionsTools() {
        let expectations: [(InsightKind, String)] = [
            (.repeatedWorkflow, "SKILL.md"), (.recurringCorrection, "AGENTS.md"), (.failureGuardrail, "guardrail"), (.periodicCheck, "routine"),
        ]
        for (kind, word) in expectations {
            let text = InsightPrompt.text(for: makeInsight(kind: kind, tools: [.claudeCode, .t3Code]))
            #expect(text.contains(word))
            #expect(text.contains("Seen 7 times across Claude Code and T3 Code in 30 days."))
            #expect(text.contains("Do not apply, write or run anything until I approve."))
            #expect(!text.contains("%"))
        }
    }

    @Test func oldStoredEvidenceWithoutToolsStillDecodes() throws {
        let json = """
            {"count":3,"window":{"start":0,"duration":100},"examples":["a"]}
            """
        let data = try #require(json.data(using: .utf8))
        let evidence = try JSONDecoder().decode(InsightEvidence.self, from: data)
        #expect(evidence.tools.isEmpty)
        let roundTrip = try JSONDecoder().decode(
            InsightEvidence.self, from: JSONEncoder().encode(makeInsight(kind: .periodicCheck, tools: [.codex]).evidence))
        #expect(roundTrip.tools == [.codex])
    }
}
