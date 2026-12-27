import Testing

@testable import BethCore

@MainActor
struct SupervisedPollerTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func poller(_ operation: ScriptedOperation, interval: Duration = .seconds(120)) -> SupervisedPoller {
        let sleeper = sleeper
        let configuration = PollerConfiguration(feature: .slack, interval: interval, sleep: { try await sleeper.sleep($0) })
        return SupervisedPoller(configuration: configuration, supervisor: supervisor) { try await operation.run() }
    }

    @Test func successSleepsTheIntervalThenRunsAgain() async {
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(120)])
        #expect(supervisor.health(of: .slack) == .running)
        sleeper.wake()
        #expect(await eventually { operation.callCount == 2 })
        poller.stop()
    }

    @Test func transientFailuresClimbTheLadderThenTheFeatureFaults() async {
        let operation = ScriptedOperation([.failure(SupervisionTestError.transient)])
        let poller = poller(operation)
        poller.start()
        for step in 1...4 {
            #expect(await eventually { sleeper.durations.count == step })
            if case .retrying = supervisor.health(of: .slack) {} else { Issue.record("expected retrying at step \(step)") }
            sleeper.wake()
        }
        #expect(await eventually { supervisor.health(of: .slack).isFaulted })
        #expect(await eventually { sleeper.durations == [.seconds(30), .seconds(120), .seconds(300), .seconds(300), .seconds(300)] })
        #expect(operation.callCount == 5)
        poller.stop()
    }

    @Test func rateLimitSleepsTheServerDelay() async {
        let operation = ScriptedOperation([.failure(SupervisionTestError.rateLimited(seconds: 7)), .success(())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        #expect(sleeper.durations == [.seconds(7), .seconds(120)])
        #expect(supervisor.health(of: .slack) == .running)
        poller.stop()
    }

    @Test func repeatedWakesKeepTheProbeTimerOfAFaultedPoller() async {
        let operation = ScriptedOperation([.failure(SupervisionTestError.transient)])
        let poller = poller(operation)
        poller.start()
        for step in 1...4 {
            #expect(await eventually { sleeper.durations.count == step })
            sleeper.wake()
        }
        #expect(await eventually { sleeper.durations.count == 5 && supervisor.health(of: .slack).isFaulted })
        poller.wake()
        poller.wake()
        await settle()
        #expect(sleeper.durations.count == 5)
        #expect(operation.callCount == 5)
        sleeper.wake()
        #expect(await eventually { operation.callCount == 6 })
        poller.stop()
    }

    @Test func aPermanentFailureFaultsAtOnceAndStopsCalling() async {
        let operation = ScriptedOperation([.failure(SupervisionTestError.permanent)])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { supervisor.health(of: .slack).isFaulted })
        #expect(await eventually { !poller.isRunning })
        await settle()
        #expect(operation.callCount == 1)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func cancellationExitsWithoutFaulting() async {
        let operation = ScriptedOperation([.failure(CancellationError())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { !poller.isRunning })
        #expect(operation.callCount == 1)
        #expect(supervisor.health(of: .slack) == .running)
        #expect(sleeper.durations.isEmpty)
    }

    @Test func stopCancelsASleepingLoop() async {
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        poller.stop()
        #expect(!poller.isRunning)
        sleeper.wake()
        await settle()
        #expect(operation.callCount == 1)
    }

    @Test func resumeRestartsAFaultedPoller() async {
        let operation = ScriptedOperation([.failure(SupervisionTestError.permanent)])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { supervisor.health(of: .slack).isFaulted && !poller.isRunning })
        operation.replace(with: [.success(())])
        await supervisor.resume(.slack)
        #expect(await eventually { operation.callCount == 2 && sleeper.durations.count == 1 })
        #expect(supervisor.health(of: .slack) == .running)
        poller.stop()
    }

    @Test func resumeDoesNotStartAPollerThatWasStopped() async {
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { operation.callCount == 1 })
        poller.stop()
        await supervisor.resume(.slack)
        await settle()
        #expect(!poller.isRunning)
        #expect(operation.callCount == 1)
    }

    @Test func startingTwiceNeverRunsTwoLoops() async {
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation)
        poller.start()
        poller.start()
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        await settle()
        #expect(operation.callCount == 1)
        #expect(sleeper.durations.count == 1)
        poller.stop()
    }

    @Test func restartRunsTheOperationAgainWithoutLeavingTheOldLoop() async {
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { operation.callCount == 1 })
        poller.restart()
        #expect(await eventually { operation.callCount == 2 })
        await settle()
        sleeper.wake()
        await settle()
        #expect(operation.callCount == 3)
        poller.stop()
    }

    @Test func aPausedFeatureNeverRuns() async {
        supervisor.pause(.slack, reason: .user)
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { !poller.isRunning })
        #expect(operation.callCount == 0)
    }

    @Test func aFeaturePausedBySafeModeNeverRuns() async {
        let safe = makeSupervisor(isSafeModeRequested: true)
        let operation = ScriptedOperation([.success(())])
        let sleeper = sleeper
        let configuration = PollerConfiguration(feature: .slack, interval: .seconds(1), sleep: { try await sleeper.sleep($0) })
        let poller = SupervisedPoller(configuration: configuration, supervisor: safe) { try await operation.run() }
        poller.start()
        #expect(await eventually { !poller.isRunning })
        #expect(operation.callCount == 0)
    }

    @Test func droppingThePollerEndsItsLoop() async {
        let operation = ScriptedOperation([.success(())])
        weak var weakPoller: SupervisedPoller?
        do {
            let poller = poller(operation)
            weakPoller = poller
            poller.start()
            #expect(await eventually { sleeper.durations.count == 1 })
        }
        #expect(await eventually { weakPoller == nil })
        sleeper.wake()
        await settle()
        #expect(operation.callCount == 1)
    }

    @Test func aSkippedRunNeitherResetsTheBreakerNorCountsAsAFailure() async {
        let operation = ScriptedOperation([
            .failure(SupervisionTestError.transient), .failure(OperationSkipped()), .failure(SupervisionTestError.transient),
        ])
        let poller = poller(operation, interval: .seconds(7))
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        if case .retrying = supervisor.health(of: .slack) {} else { Issue.record("skip must keep the retrying state") }
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 3 })
        #expect(sleeper.durations == [.seconds(30), .seconds(7), .seconds(120)])
        poller.stop()
    }

    @Test func aPollerStartedDuringARetryWaitsForTheScheduledTime() async {
        supervisor.report(SupervisionTestError.transient, for: .slack)
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(30)])
        #expect(operation.callCount == 0)
        sleeper.wake()
        #expect(await eventually { operation.callCount == 1 })
        poller.stop()
    }
}
