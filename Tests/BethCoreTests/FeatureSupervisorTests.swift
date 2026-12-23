import Foundation
import Testing

@testable import BethCore

@MainActor
struct FeatureSupervisorTests {
    @Test func everyFeatureStartsRunningInNormalMode() {
        let supervisor = makeSupervisor()
        #expect(supervisor.launchMode == .normal)
        #expect(supervisor.health.count == FeatureId.allCases.count)
        #expect(supervisor.health.values.allSatisfy { $0 == .running })
        #expect(FeatureId.allCases.allSatisfy(supervisor.isAllowed))
    }

    @Test func safeModePausesWhatStartupPauses() {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        #expect(supervisor.launchMode == .safe)
        #expect(supervisor.health(of: .slack) == .paused(.safeMode))
        #expect(!supervisor.isAllowed(.slack))
        #expect(supervisor.health(of: .updates) == .running)
        #expect(supervisor.isAllowed(.updates))
    }

    @Test func aQuarantinedFeatureIsPausedAsQuarantined() {
        let supervisor = makeSupervisor(failedStarts: 1, during: .slack)
        #expect(supervisor.health(of: .slack) == .paused(.quarantined(nil)))
        #expect(!supervisor.isAllowed(.slack))
        #expect(supervisor.isAllowed(.tasks))
    }

    @Test func aTransientErrorRetriesWithTheLadderDelay() {
        let supervisor = makeSupervisor()
        let decision = supervisor.report(SupervisionTestError.transient, for: .slack)
        #expect(decision == .retry(after: .seconds(30)))
        guard case .retrying(let report, let nextAttemptAt) = supervisor.health(of: .slack) else {
            Issue.record("expected retrying")
            return
        }
        #expect(report.feature == .slack)
        #expect(report.message == "Temporary problem.")
        #expect(report.appVersion == "1.0.0")
        #expect(nextAttemptAt == supervisionClock.addingTimeInterval(30))
        #expect(supervisor.isAllowed(.slack))
    }

    @Test func aPermanentErrorFaultsAndBlocksTheFeature() {
        let supervisor = makeSupervisor()
        #expect(supervisor.report(SupervisionTestError.permanent, for: .slack) == .open)
        #expect(supervisor.health(of: .slack).isFaulted)
        #expect(!supervisor.isAllowed(.slack))
        #expect(supervisor.isAllowed(.tasks))
    }

    @Test func anUnclassifiedErrorCountsAsTransient() {
        let supervisor = makeSupervisor()
        let error = NSError(domain: "Example", code: 4, userInfo: [NSLocalizedDescriptionKey: "Something odd."])
        #expect(supervisor.report(error, for: .tasks) == .retry(after: .seconds(30)))
        #expect(supervisor.health(of: .tasks).report?.message == "Something odd.")
    }

    @Test func fiveTransientErrorsOpenTheBreaker() {
        let supervisor = makeSupervisor()
        let decisions = (1...5).map { _ in supervisor.report(SupervisionTestError.transient, for: .slack) }
        #expect(decisions.last == .open)
        #expect(supervisor.health(of: .slack).isFaulted)
    }

    @Test func theSameErrorCountsRepeats() {
        let supervisor = makeSupervisor()
        supervisor.report(SupervisionTestError.transient, for: .slack)
        supervisor.report(SupervisionTestError.transient, for: .slack)
        #expect(supervisor.health(of: .slack).report?.repeatCount == 2)
        supervisor.report(SupervisionTestError.rateLimited(seconds: 3), for: .slack)
        #expect(supervisor.health(of: .slack).report?.repeatCount == 1)
    }

    @Test func cancellationIsNotAFailure() {
        let supervisor = makeSupervisor()
        supervisor.report(CancellationError(), for: .slack)
        #expect(supervisor.health(of: .slack) == .running)
    }

    @Test func successClearsRetryingAndResetsTheLadder() {
        let supervisor = makeSupervisor()
        supervisor.report(SupervisionTestError.transient, for: .slack)
        supervisor.report(SupervisionTestError.transient, for: .slack)
        supervisor.reportSuccess(for: .slack)
        #expect(supervisor.health(of: .slack) == .running)
        #expect(supervisor.report(SupervisionTestError.transient, for: .slack) == .retry(after: .seconds(30)))
    }

    @Test func successDoesNotClearAFault() {
        let supervisor = makeSupervisor()
        supervisor.report(SupervisionTestError.permanent, for: .slack)
        supervisor.reportSuccess(for: .slack)
        #expect(supervisor.health(of: .slack).isFaulted)
    }

    @Test func resumeClearsAFaultResetsTheBreakerAndCallsTheHandler() async {
        let supervisor = makeSupervisor()
        var resumed: [FeatureId] = []
        supervisor.addResumeHandler(for: .slack) { resumed.append(.slack) }
        supervisor.report(SupervisionTestError.permanent, for: .slack)
        await supervisor.resume(.slack)
        #expect(supervisor.health(of: .slack) == .running)
        #expect(supervisor.isAllowed(.slack))
        #expect(resumed == [.slack])
        #expect(supervisor.report(SupervisionTestError.transient, for: .slack) == .retry(after: .seconds(30)))
    }

    @Test func resumeStartsAFeatureThatSafeModePaused() async {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        var started: [FeatureId] = []
        await supervisor.startup.run([StartupStep(feature: .slack) { started.append(.slack) }])
        #expect(started.isEmpty)
        await supervisor.resume(.slack)
        #expect(started == [.slack])
        #expect(supervisor.health(of: .slack) == .running)
        #expect(supervisor.isAllowed(.slack))
    }

    @Test func resumeAllStartsEverythingPausedAndClearsFaults() async {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        var started: [FeatureId] = []
        let steps = [FeatureId.slack, .tasks].map { feature in StartupStep(feature: feature) { started.append(feature) } }
        await supervisor.startup.run(steps)
        supervisor.report(SupervisionTestError.permanent, for: .updates)
        await supervisor.resumeAll()
        #expect(started == [.slack, .tasks])
        #expect(supervisor.health(of: .slack) == .running)
        #expect(supervisor.health(of: .updates) == .running)
    }

    @Test func pauseBlocksTheFeatureUntilResume() async {
        let supervisor = makeSupervisor()
        supervisor.pause(.slack, reason: .user)
        #expect(supervisor.health(of: .slack) == .paused(.user))
        #expect(!supervisor.isAllowed(.slack))
        supervisor.report(SupervisionTestError.permanent, for: .slack)
        #expect(supervisor.health(of: .slack) == .paused(.user))
        supervisor.reportSuccess(for: .slack)
        #expect(supervisor.health(of: .slack) == .paused(.user))
        await supervisor.resume(.slack)
        #expect(supervisor.health(of: .slack) == .running)
    }

    @Test func performRunsTheActionAndMarksSuccess() async {
        let supervisor = makeSupervisor()
        supervisor.report(SupervisionTestError.transient, for: .slack)
        var didRun = false
        await supervisor.perform(.slack) { didRun = true }
        #expect(didRun)
        #expect(supervisor.health(of: .slack) == .running)
    }

    @Test func performRecordsAThrownErrorInsteadOfRethrowing() async {
        let supervisor = makeSupervisor()
        await supervisor.perform(.slack) { throw SupervisionTestError.permanent }
        #expect(supervisor.health(of: .slack).report?.message == "Permanent problem.")
        #expect(supervisor.health(of: .slack).isFaulted)
    }

    @Test func performIgnoresCancellation() async {
        let supervisor = makeSupervisor()
        await supervisor.perform(.slack) { throw CancellationError() }
        #expect(supervisor.health(of: .slack) == .running)
    }

    @Test func aSecretInAnErrorMessageNeverReachesTheReport() {
        let supervisor = makeSupervisor()
        let secret = "ghp_" + String(repeating: "a1B2", count: 9)
        supervisor.report(SupervisionTestError(failureKind: .permanent, message: "Rejected \(secret)"), for: .slack)
        let report = supervisor.health(of: .slack).report
        #expect(report?.message.isEmpty == true)
        #expect(report?.copyText.contains(secret) == false)
    }

    @Test func performDoesNothingWhileTheUserPausedTheFeature() async {
        let supervisor = makeSupervisor()
        supervisor.pause(.slack, reason: .user)
        var didRun = false
        await supervisor.perform(.slack) {
            didRun = true
            throw SupervisionTestError.permanent
        }
        #expect(!didRun)
        #expect(supervisor.health(of: .slack) == .paused(.user))
        #expect(supervisor.report(SupervisionTestError.transient, for: .tasks) == .retry(after: .seconds(30)))
    }

    @Test func performDoesNothingWhileSafeModePausedTheFeature() async {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        var didRun = false
        await supervisor.perform(.slack) { didRun = true }
        #expect(!didRun)
        #expect(supervisor.health(of: .slack) == .paused(.safeMode))
    }

    @Test func aSkippedActionChangesNothing() async {
        let supervisor = makeSupervisor()
        supervisor.report(SupervisionTestError.transient, for: .slack)
        await supervisor.perform(.slack) { throw OperationSkipped() }
        #expect(supervisor.health(of: .slack).report?.repeatCount == 1)
        if case .retrying = supervisor.health(of: .slack) {} else { Issue.record("expected retrying") }
        #expect(supervisor.report(SupervisionTestError.transient, for: .slack) == .retry(after: .seconds(120)))
    }

    @Test func diagnosticsListsSupervisedAndNonRunningFeaturesOnly() {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        #expect(supervisor.visibleFeatures.contains(.slack))
        #expect(!supervisor.visibleFeatures.contains(.updates))
        let normal = makeSupervisor()
        #expect(normal.visibleFeatures.isEmpty)
        normal.markSupervised(.slack)
        normal.report(SupervisionTestError.permanent, for: .tasks)
        #expect(normal.visibleFeatures == [.slack, .tasks])
    }
}
