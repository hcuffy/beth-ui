import Foundation
import Testing

@testable import BethCore

struct LaunchContextSafeModeTests {
    private func context(failedStarts: Int, during feature: FeatureId? = nil, isSafeModeRequested: Bool = false) -> LaunchContext {
        let record = LaunchRecord(startedAt: Date(timeIntervalSince1970: 0), appVersion: "1.0.0", phase: .starting(feature))
        let decision = LaunchVerdict.decide(records: Array(repeating: record, count: failedStarts), crashes: [])
        return LaunchContext(decision: decision, isSafeModeRequested: isSafeModeRequested)
    }

    @Test func theFlagOrShiftRequestsSafeMode() {
        #expect(LaunchContext.isSafeModeRequested(arguments: ["Beth", "--safe-mode"], isShiftHeld: false))
        #expect(LaunchContext.isSafeModeRequested(arguments: ["Beth"], isShiftHeld: true))
        #expect(!LaunchContext.isSafeModeRequested(arguments: ["Beth", "--reset-settings"], isShiftHeld: false))
    }

    @Test func aRequestForcesSafeModeOnAHealthyStart() {
        let forced = context(failedStarts: 0, isSafeModeRequested: true)

        #expect(forced.mode == .safe)
        #expect(!forced.allows(.slack))
        #expect(forced.allows(.updates))
        #expect(forced.headline(paused: [.slack]) == "Beth started in Safe Mode. Paused: Slack.")
    }

    @Test func aRequestNeverWeakensMinimalMode() {
        let minimal = context(failedStarts: 3, isSafeModeRequested: true)

        #expect(minimal.mode == .minimal(promptReset: false))
        #expect(!minimal.allows(.sessions))
        #expect(minimal.allows(.updates))
    }

    @Test(arguments: [(0, false), (3, false), (4, true), (6, true)])
    func resetIsSuggestedOnlyFromFourFailedStarts(streak: Int, isSuggested: Bool) {
        #expect(context(failedStarts: streak).suggestsReset == isSuggested)
    }

    @Test func theHeadlineCountsTheFailedStarts() {
        let safe = context(failedStarts: 2, during: .slack)

        #expect(safe.headline(paused: [.slack]) == "Beth started in Safe Mode: it quit 2 times while starting. Paused: Slack.")
    }

    @Test func oneFailedStartPausesOnlyTheFeatureThatWasStarting() {
        let normal = context(failedStarts: 1, during: .slack)

        #expect(normal.mode == .normal)
        #expect(FeatureId.allCases.filter { !normal.allows($0) } == [.slack])
        #expect(normal.headline(paused: [.slack]) == "Beth paused Slack because it quit while that was starting.")
    }

    @Test func theReportNamesModeAndPausedFeatures() {
        let report = context(failedStarts: 2, during: .slack).report(paused: [.slack, .tasks], appVersion: "1.2.3", osVersion: "26.0")

        #expect(report.contains("Beth: 1.2.3"))
        #expect(report.contains("Mode: safe"))
        #expect(report.contains("Failed starts in a row: 2"))
        #expect(report.contains("Paused: Slack, Tasks"))
        #expect(report.contains("Quit while starting: Slack"))
    }
}
