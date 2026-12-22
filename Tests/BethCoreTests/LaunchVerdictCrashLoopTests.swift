import Foundation
import Testing

@testable import BethCore

struct LaunchVerdictCrashLoopTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    private func record(_ phase: LaunchPhase) -> LaunchRecord {
        LaunchRecord(startedAt: start, appVersion: "1.0.0", phase: phase)
    }

    private func crash(_ feature: FeatureId?, offset: TimeInterval = 1) -> CrashSummary {
        CrashSummary(
            identity: .init(incidentId: "incident-\(offset)", timestamp: start.addingTimeInterval(offset), appVersion: "1.0.0"),
            failure: .init(exceptionType: "EXC_CRASH", signal: "SIGABRT"), trace: .init(frames: [], attributedFeature: feature))
    }

    @Test(arguments: [
        (0, LaunchMode.normal), (1, .normal), (2, .safe), (3, .minimal(promptReset: false)), (4, .minimal(promptReset: true)),
        (8, .minimal(promptReset: true)),
    ])
    func modeFollowsTheStreak(streak: Int, mode: LaunchMode) {
        let records = Array(repeating: record(.starting(nil)), count: streak)
        let decision = LaunchVerdict.decide(records: records, crashes: [])
        #expect(decision.mode == mode)
        #expect(decision.uncleanStreak == streak)
    }

    @Test(arguments: [LaunchPhase.stable, .exitedCleanly])
    func stableOrCleanExitResetsTheStreak(phase: LaunchPhase) {
        let records = [record(.starting(.slack)), record(.starting(.slack)), record(phase)]
        let decision = LaunchVerdict.decide(records: records, crashes: [])
        #expect(decision.mode == .normal)
        #expect(decision.uncleanStreak == 0)
        #expect(decision.quarantinedFeatures.isEmpty)
    }

    @Test func oneFailedStartQuarantinesTheBreadcrumb() {
        let decision = LaunchVerdict.decide(records: [record(.starting(.voice))], crashes: [crash(.slack)])
        #expect(decision.quarantinedFeatures == [.voice])
    }

    @Test func missingBreadcrumbFallsBackToTheCrash() {
        let decision = LaunchVerdict.decide(records: [record(.starting(nil))], crashes: [crash(.slack)])
        #expect(decision.quarantinedFeatures == [.slack])
    }

    @Test func streakKeepsEveryBreadcrumb() {
        let records = [record(.starting(.voice)), record(.starting(.calendar))]
        #expect(LaunchVerdict.decide(records: records, crashes: []).quarantinedFeatures == [.voice, .calendar])
    }

    @Test func crashAfterStableStaysNormalAndQuarantines() {
        let decision = LaunchVerdict.decide(records: [record(.stable)], crashes: [crash(.focus, offset: 2), crash(.slack)])
        #expect(decision.mode == .normal)
        #expect(decision.latestCrash == crash(.focus, offset: 2))
        #expect(decision.quarantinedFeatures == [.focus])
    }

    @Test func crashesBeforeTheLastLaunchOrBeforeACleanExitAreIgnored() {
        let stale = LaunchVerdict.decide(records: [record(.stable)], crashes: [crash(.slack, offset: -1)])
        let clean = LaunchVerdict.decide(records: [record(.exitedCleanly)], crashes: [crash(.slack)])
        #expect(stale.latestCrash == nil)
        #expect(clean.latestCrash == nil)
        #expect(stale.quarantinedFeatures.isEmpty && clean.quarantinedFeatures.isEmpty)
    }
}
