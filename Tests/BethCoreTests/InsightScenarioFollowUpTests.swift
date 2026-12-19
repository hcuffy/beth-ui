import Foundation
import Testing

@testable import BethCore

struct InsightScenarioCase: Sendable, CustomTestStringConvertible {
    var kind: InsightKind
    var isLong = false
    var make: @Sendable ([Date]) -> [InsightParsedSession]
    var testDescription: String { kind.rawValue + (isLong ? "-long" : "") }
}

let insightScenarioCases: [InsightScenarioCase] = [
    InsightScenarioCase(kind: .repeatedWorkflow) { dates in
        dates.enumerated().map { index, date in
            makeScenarioSession(
                id: "wf-\(index)", prompts: [("Run the full test suite now", date), ("Then fix any lint failures", date + 60)])
        }
    },
    InsightScenarioCase(kind: .recurringCorrection) { dates in
        dates.enumerated().map { index, date in
            makeScenarioSession(id: "co-\(index)", prompts: [("No, don't use force unwrap in this code", date)])
        }
    },
    InsightScenarioCase(kind: .failureGuardrail) { dates in
        dates.enumerated().map { index, date in
            let failure = InsightCommandFailure(words: ["make", "lint"], step: "lint")
            return InsightParsedSession(
                id: "fa-\(index)", events: [InsightSessionEvent(date: date, kind: .commandFailure(failure))], tool: .codex)
        }
    },
    InsightScenarioCase(kind: .periodicCheck) { dates in
        dates.enumerated().map { index, date in
            makeScenarioSession(id: "pc-\(index)", prompts: [("Review the open pull requests and summarize status", date)])
        }
    },
]

let insightLongKeyScenarioCases: [InsightScenarioCase] = [
    InsightScenarioCase(kind: .repeatedWorkflow, isLong: true) { dates in
        dates.enumerated().map { index, date in
            makeScenarioSession(
                id: "wl-\(index)",
                prompts: [
                    ("Reconfigure authentication middleware infrastructure", date), ("Regenerate documentation changelog regression", date + 60),
                ])
        }
    },
    InsightScenarioCase(kind: .recurringCorrection, isLong: true) { dates in
        dates.enumerated().map { index, date in
            makeScenarioSession(
                id: "cl-\(index)", prompts: [("No, don't use authentication middleware infrastructure configuration documentation", date)])
        }
    },
    InsightScenarioCase(kind: .periodicCheck, isLong: true) { dates in
        dates.enumerated().map { index, date in
            makeScenarioSession(
                id: "pl-\(index)", prompts: [("Review infrastructure authentication configuration documentation regression", date)])
        }
    },
]

@MainActor
struct InsightScenarioFollowUpTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day = 24.0 * 3600

    private func makeStore(clock: InsightClockBox, paths: BethSupportPaths) throws -> InsightStore {
        let name = "beth.tests.scenario.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        return InsightStore(
            settings: InsightsSettings(userDefaults: userDefaults), storage: InsightStorage(paths: paths), scanner: EmptyInsightScanner(),
            clock: { clock.now })
    }

    private func result(_ sessions: [InsightParsedSession], at date: Date, tracked: Set<String> = []) -> InsightScanResult {
        let analysis = InsightAnalyzer.analyze(makeScenarioInput(now: date, sessions: sessions, tracked: tracked))
        return InsightScanResult(insights: analysis.insights, skippedProtectedCount: 0, occurrences: analysis.occurrences)
    }

    @Test(arguments: insightScenarioCases + insightLongKeyScenarioCases) private func doneThenRecountAfterSevenDays(scenario: InsightScenarioCase)
        throws
    {
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-scenario-followup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let clock = InsightClockBox(now)
        let store = try makeStore(clock: clock, paths: paths)
        store.turnOn()
        let before = [1.0, 2, 3, 10, 20].map { now - $0 * day }
        store.apply(result(scenario.make(before), at: now))
        let insight = try #require(store.insights.first { $0.kind == scenario.kind })
        #expect(!scenario.isLong || insight.signalKey.count > InsightRedactor.maximumLength)
        store.markDone(id: insight.id)
        guard case .accepted(let acceptance) = try #require(store.insights.first { $0.id == insight.id }).status else {
            Issue.record("not accepted")
            return
        }
        #expect(acceptance.countBefore == 3)
        clock.now = now + 8 * day
        let after = before + [now + 3 * day]
        store.apply(result(scenario.make(after), at: clock.now, tracked: store.trackedSignalKeys))
        guard case .verified(let outcome) = try #require(store.insights.first { $0.id == insight.id }).status else {
            Issue.record("not verified")
            return
        }
        #expect(outcome.countBefore == 3)
        #expect(outcome.countAfter == 1)
        #expect(InsightFollowUp.outcomeText(outcome) == "Before 3/week, after 1/week")
    }

    @Test(arguments: insightScenarioCases + insightLongKeyScenarioCases) private func trackedKeyIsRecountedEvenWhenNoLongerSuggested(
        scenario: InsightScenarioCase
    ) throws {
        let dates = [1.0, 2, 3, 10, 20].map { now - $0 * day }
        let first = result(scenario.make(dates), at: now)
        let key = try #require(first.insights.first { $0.kind == scenario.kind }).signalKey
        let later = result(scenario.make([now - 20 * day]), at: now + 8 * day, tracked: [key])
        #expect(later.insights.filter { $0.kind == scenario.kind }.isEmpty)
        #expect(later.occurrences[key]?.count == 1)
    }
}
