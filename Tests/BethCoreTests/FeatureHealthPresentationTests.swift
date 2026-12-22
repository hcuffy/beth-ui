import Foundation
import Testing

@testable import BethCore

@MainActor
struct FeatureHealthPresentationTests {
    private func report(message: String) -> ErrorReport {
        let occurrence = ErrorReport.Occurrence(occurredAt: supervisionClock, appVersion: "1.0.0", osVersion: "26.0")
        return ErrorReport(feature: .slack, content: .init(title: "Slack error", message: message), occurrence: occurrence)
    }

    @Test func statusTextNamesEveryState() {
        #expect(FeatureHealth.running.statusText == "Running")
        #expect(FeatureHealth.retrying(report(message: "Offline."), nextAttemptAt: supervisionClock).statusText == "Retrying: Offline.")
        #expect(FeatureHealth.faulted(report(message: "Slack rejected the token.")).statusText == "Stopped: Slack rejected the token.")
        #expect(FeatureHealth.faulted(report(message: "")).statusText == "Stopped")
        #expect(FeatureHealth.paused(.safeMode).statusText == "Paused by Safe Mode")
        #expect(FeatureHealth.paused(.quarantined(nil)).statusText == "Paused because Beth quit while starting it")
        #expect(FeatureHealth.paused(.user).statusText == "Paused")
    }

    @Test func onlyStoppedAndPausedFeaturesCanResume() {
        let failure = report(message: "x")
        #expect(!FeatureHealth.running.canResume)
        #expect(!FeatureHealth.retrying(failure, nextAttemptAt: supervisionClock).canResume)
        #expect(FeatureHealth.faulted(failure).canResume)
        #expect(FeatureHealth.paused(.safeMode).canResume)
    }

    @Test func onlyAFaultShowsABanner() {
        let failure = report(message: "x")
        #expect(FeatureHealth.faulted(failure).faultReport == failure)
        #expect(FeatureHealth.retrying(failure, nextAttemptAt: supervisionClock).faultReport == nil)
        #expect(FeatureHealth.retrying(failure, nextAttemptAt: supervisionClock).report == failure)
        #expect(FeatureHealth.running.faultReport == nil)
        #expect(FeatureHealth.paused(.user).report == nil)
    }

    @Test func bannerTextNamesTheFeatureAndTheMessage() {
        #expect(report(message: "Slack rejected the token.").bannerText == "Slack stopped: Slack rejected the token.")
        #expect(report(message: "").bannerText == "Slack stopped. Copy the report for details.")
        #expect(report(message: "Line one\nline two").bannerText == "Slack stopped: Line one line two")
    }

    @Test func aFaultFromTheSupervisorDrivesTheBanner() {
        let supervisor = makeSupervisor()
        supervisor.report(SlackError.unauthorized, for: .slack)
        #expect(supervisor.health(of: .slack).faultReport?.bannerText == "Slack stopped: Slack rejected the token.")
        #expect(supervisor.health(of: .tasks).faultReport == nil)
    }
}
