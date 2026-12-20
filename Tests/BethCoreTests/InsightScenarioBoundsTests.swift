import Foundation
import Testing

@testable import BethCore

struct InsightScenarioBoundsTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func sequencesKeepOnlyTheNewestPrompts() {
        let sessions = (0..<10).map { session in
            let prompts = (0..<450).map { index -> (String, Date) in
                let minutesAgo = Double((9 - session) * 450 + (450 - index))
                let timestamp = now.addingTimeInterval(-minutesAgo * 60)
                return ("Question number \(index) about the build", timestamp)
            }
            return makeScenarioSession(id: "bulk-\(session)", prompts: prompts)
        }
        let input = makeScenarioInput(now: now, sessions: sessions)
        let sequences = InsightScenarioPrompts.sequences(input: input)
        let kept = sequences.flatMap(\.prompts)
        #expect(kept.count == InsightScenarioPrompts.maximumEntries)
        let allDates = sessions.flatMap(\.events).map(\.date).sorted()
        #expect(kept.map(\.date).min() == allDates[allDates.count - InsightScenarioPrompts.maximumEntries])
        #expect(InsightScenarioPrompts.entries(input: input).count == InsightScenarioPrompts.maximumEntries)
    }

    @Test func smallInputsAreNotTrimmed() {
        let session = makeScenarioSession(id: "small", prompts: [("One question here today", now - 60), ("Another question here today", now - 30)])
        let sequences = InsightScenarioPrompts.sequences(input: makeScenarioInput(now: now, sessions: [session]))
        #expect(sequences.flatMap(\.prompts).count == 2)
    }

    @Test func routineNeedsACheckWordInAnyPromptOfTheCluster() {
        let day = 86_400.0
        let texts = [
            ("Open pull requests nightly build", 23.0), ("Open pull requests nightly build status", 16),
            ("Open pull requests nightly build status", 9),
            ("Open pull requests nightly build status", 1),
        ]
        let sessions = texts.enumerated().map { index, item in
            makeScenarioSession(id: "r-\(index)", prompts: [(item.0, now - item.1 * day)])
        }
        let insights = InsightAnalyzer.analyze(makeScenarioInput(now: now, sessions: sessions)).insights
        #expect(insights.filter { $0.kind == .periodicCheck }.count == 1)
    }

    @Test func routineWithoutAnyCheckWordStaysOut() {
        let day = 86_400.0
        let sessions = [23.0, 16, 9, 1].enumerated().map { index, offset in
            makeScenarioSession(id: "n-\(index)", prompts: [("Open pull requests nightly build", now - offset * day)])
        }
        #expect(InsightAnalyzer.analyze(makeScenarioInput(now: now, sessions: sessions)).insights.filter { $0.kind == .periodicCheck }.isEmpty)
    }
}
