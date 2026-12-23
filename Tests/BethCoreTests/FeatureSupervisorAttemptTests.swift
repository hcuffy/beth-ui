import Testing

@testable import BethCore

@MainActor
struct FeatureSupervisorAttemptTests {
    @Test func aSuccessReturnsTheValueAndKeepsTheFeatureRunning() {
        let supervisor = makeSupervisor()
        let value = supervisor.attempt(.helper) { 7 }
        #expect(value == 7)
        #expect(supervisor.health(of: .helper) == .running)
    }

    @Test func aPermanentFailureFaultsAtOnceWithTheErrorMessage() {
        let supervisor = makeSupervisor()
        let value: Int? = supervisor.attempt(.helper) { throw SupervisionTestError.permanent }
        #expect(value == nil)
        #expect(supervisor.health(of: .helper).isFaulted)
        #expect(supervisor.health(of: .helper).faultReport?.message == "Permanent problem.")
    }

    @Test func aTransientFailureSchedulesARetryAndASuccessResetsTheBreaker() {
        let supervisor = makeSupervisor()
        supervisor.attempt(.connector) { throw SupervisionTestError.transient }
        if case .retrying = supervisor.health(of: .connector) {} else { Issue.record("expected retrying") }
        supervisor.attempt(.connector) {}
        #expect(supervisor.health(of: .connector) == .running)
        #expect(supervisor.report(SupervisionTestError.transient, for: .connector) == .retry(after: .seconds(30)))
    }

    @Test func aPausedFeatureIsNotStarted() {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        var didRun = false
        let value: Int? = supervisor.attempt(.connector) {
            didRun = true
            return 1
        }
        #expect(value == nil)
        #expect(!didRun)
        #expect(supervisor.health(of: .connector) == .paused(.safeMode))
    }

    @Test func aFeatureAllowedInSafeModeStillStarts() {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        #expect(supervisor.attempt(.helper) { "started" } == "started")
    }

    @Test func clearDropsAFaultAndTheBreakerHistory() {
        let supervisor = makeSupervisor()
        supervisor.attempt(.mcpServers) { throw SupervisionTestError.permanent }
        supervisor.clear(.mcpServers)
        #expect(supervisor.health(of: .mcpServers) == .running)
        #expect(supervisor.report(SupervisionTestError.transient, for: .mcpServers) == .retry(after: .seconds(30)))
    }

    @Test func resumeCallsEveryHandlerOfAFeature() async {
        let supervisor = makeSupervisor()
        var calls: [String] = []
        supervisor.addResumeHandler(for: .sessions) { calls.append("processes") }
        supervisor.addResumeHandler(for: .sessions) { calls.append("herdr") }
        supervisor.report(SupervisionTestError.permanent, for: .sessions)
        await supervisor.resume(.sessions)
        #expect(calls == ["processes", "herdr"])
        #expect(supervisor.health(of: .sessions) == .running)
    }

    @Test func aRegisteredFeatureShowsInTheWatchedList() {
        let supervisor = makeSupervisor()
        supervisor.addResumeHandler(for: .helper) {}
        #expect(supervisor.visibleFeatures == [.helper])
    }
}
