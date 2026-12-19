import Foundation
import Testing

@testable import BethCore

struct InsightScenarioDetectorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day = 24.0 * 3600

    private func ago(_ days: Double, minutes: Double = 0) -> Date { now - days * day + minutes * 60 }

    private func analyze(_ sessions: [InsightParsedSession]) -> [Insight] {
        InsightAnalyzer.analyze(makeScenarioInput(now: now, sessions: sessions)).insights
    }

    private func workflowSessions() -> [InsightParsedSession] {
        let tools: [InsightSessionTool] = [.claudeCode, .t3Code, .cursor, .claudeCode]
        return tools.enumerated().map { index, tool in
            makeScenarioSession(
                id: "wf-\(index)", tool: tool,
                prompts: [
                    ("Run the full test suite now", ago(Double(index) * 5 + 1)),
                    ("Then fix any lint failures", ago(Double(index) * 5 + 1, minutes: 2)),
                ])
        }
    }

    @Test func repeatedWorkflowAcrossToolsMakesOneSuggestion() throws {
        let insights = analyze(workflowSessions())
        let workflows = insights.filter { $0.kind == .repeatedWorkflow }
        #expect(workflows.count == 1)
        let workflow = try #require(workflows.first)
        #expect(workflow.evidence.count == 4)
        #expect(workflow.evidence.tools == [.claudeCode, .t3Code, .cursor])
        #expect(workflow.title.hasPrefix("Create a reusable workflow:"))
        #expect(workflow.estimatedMinutesPerWeek == 4)
    }

    @Test func twoSessionsAreNotEnoughForAWorkflow() {
        #expect(analyze(Array(workflowSessions().prefix(2))).filter { $0.kind == .repeatedWorkflow }.isEmpty)
    }

    @Test func sameWordsTwiceInARowAreNotAWorkflow() {
        let sessions = (0..<4).map { index in
            makeScenarioSession(
                id: "echo-\(index)",
                prompts: [("Keep going on this task", ago(Double(index) + 1)), ("Keep going on this task", ago(Double(index) + 1, minutes: 1))])
        }
        #expect(analyze(sessions).filter { $0.kind == .repeatedWorkflow }.isEmpty)
    }

    private func correctionSessions(_ phrase: String = "No, don't use force unwrap in this code") -> [InsightParsedSession] {
        [.claudeCode, .codex, .t3Code].enumerated().map { index, tool in
            makeScenarioSession(id: "co-\(index)", tool: tool, prompts: [(phrase, ago(Double(index) + 1))])
        }
    }

    @Test func recurringCorrectionAcrossSessionsMakesOneRuleSuggestion() throws {
        let insights = analyze(correctionSessions())
        let corrections = insights.filter { $0.kind == .recurringCorrection }
        #expect(corrections.count == 1)
        let correction = try #require(corrections.first)
        #expect(correction.evidence.count == 3)
        #expect(correction.evidence.tools == [.claudeCode, .t3Code, .codex])
        #expect(correction.evidence.examples.contains("In 3 separate sessions"))
    }

    @Test func correctionDoesNotAlsoProduceACreateSkill() {
        let sessions = (0..<6).map { index in
            makeScenarioSession(
                id: "many-\(index)", prompts: [("No, don't use force unwrap in this code", ago(Double(index) * 0.5 + 1))])
        }
        let insights = analyze(sessions)
        #expect(insights.filter { $0.kind == .recurringCorrection }.count == 1)
        #expect(insights.filter { $0.kind == .createSkill }.isEmpty)
    }

    @Test func oppositeAdviceDoesNotMerge() {
        let sessions =
            correctionSessions("Don't use pnpm here")
            + correctionSessions("Use pnpm instead of yarn").map {
                var copy = $0
                copy.id += "-b"
                return copy
            }
        let rules = analyze(sessions).filter { $0.kind == .recurringCorrection }
        #expect(rules.count == 2)
        #expect(Set(rules.map(\.signalKey)).count == 2)
    }

    @Test func singleSessionCorrectionsAreNotRecurring() {
        let session = makeScenarioSession(
            id: "one", prompts: (0..<4).map { ("No, don't use force unwrap in this code", ago(Double($0) + 1)) })
        #expect(analyze([session]).filter { $0.kind == .recurringCorrection }.isEmpty)
    }

    private struct FailureFixture {
        var id: String
        var tool: InsightSessionTool
        var count: Int
        var offset: Double
    }

    private func failure(_ fixture: FailureFixture) -> InsightParsedSession {
        let event = InsightSessionEvent(
            date: ago(fixture.offset), kind: .commandFailure(InsightCommandFailure(words: ["make", "lint"], step: "lint")))
        return InsightParsedSession(id: fixture.id, events: Array(repeating: event, count: fixture.count), tool: fixture.tool)
    }

    @Test func failingCommandAcrossSessionsMakesOneGuardrailAndReplacesTheOlderSuggestion() throws {
        let insights = analyze([
            failure(FailureFixture(id: "a", tool: .claudeCode, count: 3, offset: 1)),
            failure(FailureFixture(id: "b", tool: .codex, count: 1, offset: 2)),
        ])
        let guardrails = insights.filter { $0.kind == .failureGuardrail }
        #expect(guardrails.count == 1)
        #expect(insights.filter { $0.kind == .fixRecurringFailure }.isEmpty)
        let guardrail = try #require(guardrails.first)
        #expect(guardrail.evidence.count == 4)
        #expect(guardrail.evidence.tools == [.claudeCode, .codex])
        #expect(guardrail.evidence.examples.contains("Failed in 2 sessions"))
        #expect(guardrail.evidence.examples.contains { $0.hasPrefix("Stalled") })
    }

    @Test func failuresInOneSessionKeepTheOlderSuggestion() {
        let insights = analyze([failure(FailureFixture(id: "solo", tool: .claudeCode, count: 4, offset: 1))])
        #expect(insights.filter { $0.kind == .failureGuardrail }.isEmpty)
        #expect(insights.filter { $0.kind == .fixRecurringFailure }.count == 1)
    }

    private func periodic(days: [Double], text: String = "Review the open pull requests and summarize status") -> [InsightParsedSession] {
        days.enumerated().map { index, offset in
            makeScenarioSession(id: "pc-\(index)", tool: index.isMultiple(of: 2) ? .claudeCode : .cursor, prompts: [(text, ago(offset))])
        }
    }

    @Test func sameCheckOnSeveralDaysAcrossWeeksMakesOneRoutine() throws {
        let insights = analyze(periodic(days: [1, 9, 16, 23]))
        let routines = insights.filter { $0.kind == .periodicCheck }
        #expect(routines.count == 1)
        let routine = try #require(routines.first)
        #expect(routine.evidence.count == 4)
        #expect(routine.evidence.examples.contains("On 4 different days in 4 different weeks"))
        #expect(routine.evidence.tools == [.claudeCode, .cursor])
        #expect(insights.filter { $0.kind == .createSkill }.isEmpty)
    }

    @Test func checksInsideOneWeekAreNotARoutine() {
        #expect(analyze(periodic(days: [1, 2, 3, 4])).filter { $0.kind == .periodicCheck }.isEmpty)
    }

    @Test func sameDayRepeatsAreNotARoutine() {
        #expect(analyze(periodic(days: [1, 1.1, 1.2, 20])).filter { $0.kind == .periodicCheck }.isEmpty)
    }

    @Test func promptsWithoutACheckWordAreNotARoutine() {
        #expect(analyze(periodic(days: [1, 9, 16, 23], text: "Write the changelog entry for release")).filter { $0.kind == .periodicCheck }.isEmpty)
    }
}
