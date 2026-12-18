import BethCore
import Foundation
import Testing

@testable import BethCore

struct SessionStopperTests {
    private static let timing = SessionStopTiming(gracePeriod: .seconds(1), forcePeriod: .seconds(1), pollInterval: .milliseconds(250))

    private func makeStopper(table: FakeProcessTable, signaler: FakeSignaler) -> SessionStopper {
        SessionStopper(lookup: table, signaler: signaler, timing: Self.timing, sleep: { _ in })
    }

    private func stop(diesOn: Set<ProcessSignal>, result: ProcessSignalResult = .delivered) async -> (SessionStopOutcome, [String]) {
        let session = StopFixtures.session()
        let table = FakeProcessTable([StopFixtures.process(resumed: session.id)])
        let signaler = FakeSignaler(table: table, diesOn: diesOn, result: result)
        let outcome = await makeStopper(table: table, signaler: signaler).stop(session: session, among: [session])
        return (outcome, signaler.sent)
    }

    @Test func gracefulSignalComesFirstAndIsEnoughWhenTheProcessExits() async {
        let (outcome, sent) = await stop(diesOn: [.terminate])
        #expect(outcome == .stopped(wasForced: false))
        #expect(sent == ["terminate-100"])
    }

    @Test func forcedSignalFollowsOnlyWhenTheProcessSurvivesTheGracePeriod() async {
        let (outcome, sent) = await stop(diesOn: [.kill])
        #expect(outcome == .stopped(wasForced: true))
        #expect(sent == ["terminate-100", "kill-100"])
    }

    @Test func processThatSurvivesBothSignalsIsReportedAsFailure() async {
        let (outcome, sent) = await stop(diesOn: [])
        #expect(outcome == .failed("The session did not exit."))
        #expect(sent == ["terminate-100", "kill-100"])
    }

    @Test func alreadyGoneProcessCountsAsStopped() async {
        let (outcome, _) = await stop(diesOn: [], result: .noSuchProcess)
        #expect(outcome == .stopped(wasForced: false))
    }

    @Test func deniedSignalIsReported() async {
        let (outcome, sent) = await stop(diesOn: [], result: .denied)
        #expect(outcome == .failed("macOS did not allow Beth to stop this process."))
        #expect(sent == ["terminate-100"])
    }

    @Test func pidThatIsNoLongerClaudeIsNeverSignalled() async {
        let session = StopFixtures.session()
        let original = StopFixtures.process(resumed: session.id)
        let table = FakeProcessTable([original])
        let signaler = FakeSignaler(table: table, diesOn: [.terminate])
        let lookup = SwitchingLookup(
            table: table,
            replacement: ClaudeProcess(
                pid: 100, startedAt: original.startedAt, resumedSessionId: nil, isFork: false, arguments: "/usr/bin/vim notes.txt"))
        let outcome = await SessionStopper(lookup: lookup, signaler: signaler, timing: Self.timing, sleep: { _ in }).stop(
            session: session, among: [session])
        #expect(signaler.sent.isEmpty)
        guard case .failed = outcome else { Issue.record("expected failure"); return }
    }

    @Test func pidWithAnotherStartTimeIsNeverSignalled() async {
        let session = StopFixtures.session()
        let original = StopFixtures.process(resumed: session.id)
        let table = FakeProcessTable([original])
        let signaler = FakeSignaler(table: table, diesOn: [.terminate])
        var reused = original
        reused = ClaudeProcess(
            pid: 100, startedAt: original.startedAt.addingTimeInterval(600), resumedSessionId: nil, isFork: false, arguments: original.arguments)
        let lookup = SwitchingLookup(table: table, replacement: reused)
        _ = await SessionStopper(lookup: lookup, signaler: signaler, timing: Self.timing, sleep: { _ in }).stop(session: session, among: [session])
        #expect(signaler.sent.isEmpty)
    }

    @Test func ambiguousSessionIsNeverSignalled() async {
        let session = StopFixtures.session()
        let table = FakeProcessTable([StopFixtures.process(), StopFixtures.process(pid: 200)])
        let signaler = FakeSignaler(table: table, diesOn: [.terminate])
        let outcome = await makeStopper(table: table, signaler: signaler).stop(session: session, among: [session])
        #expect(signaler.sent.isEmpty)
        #expect(outcome == .failed(StopUnavailableReason.ambiguousProcess.message))
    }

    @Test func processThatChangesDuringTheGracePeriodIsNotKilled() async {
        let session = StopFixtures.session()
        let original = StopFixtures.process(resumed: session.id)
        let table = FakeProcessTable([original])
        let signaler = FakeSignaler(table: table, diesOn: [])
        let replacement = StopFixtures.process(resumed: nil, started: original.startedAt.addingTimeInterval(900))
        let sleeper: @Sendable (Duration) async -> Void = { _ in table.replace(replacement) }
        let outcome = await SessionStopper(lookup: table, signaler: signaler, timing: Self.timing, sleep: sleeper).stop(
            session: session, among: [session])
        #expect(outcome == .stopped(wasForced: false))
        #expect(signaler.sent == ["terminate-100"])
    }

    @Test func failedLookupAfterTheSignalDoesNotCountAsGoneAndStillForcesTheStop() async {
        let session = StopFixtures.session()
        let table = FakeProcessTable([StopFixtures.process(resumed: session.id)])
        let signaler = FakeSignaler(table: table, diesOn: [.kill])
        let lookup = ScriptedLookup(table: table, failsAfter: 1)
        let outcome = await SessionStopper(lookup: lookup, signaler: signaler, timing: Self.timing, sleep: { _ in }).stop(
            session: session, among: [session])
        #expect(signaler.sent == ["terminate-100", "kill-100"])
        #expect(outcome == .failed("Beth could not confirm that the session exited."))
    }

    @Test func failedLookupBeforeTheSignalSendsNothing() async {
        let session = StopFixtures.session()
        let table = FakeProcessTable([StopFixtures.process(resumed: session.id)])
        let signaler = FakeSignaler(table: table, diesOn: [.terminate])
        let lookup = ScriptedLookup(table: table, failsAfter: 0)
        let outcome = await SessionStopper(lookup: lookup, signaler: signaler, timing: Self.timing, sleep: { _ in }).stop(
            session: session, among: [session])
        #expect(signaler.sent.isEmpty)
        guard case .failed = outcome else {
            Issue.record("expected failure")
            return
        }
    }
}

private struct SwitchingLookup: ProcessLookup {
    let table: FakeProcessTable
    let replacement: ClaudeProcess

    func detectProcesses(now: Date) async -> [ClaudeProcess]? { await table.detectProcesses(now: now) }

    func process(pid: Int, now: Date) async -> ProcessLookupResult { .found(replacement) }
}
