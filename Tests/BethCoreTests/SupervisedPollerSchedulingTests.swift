import Testing

@testable import BethCore

@MainActor
struct SupervisedPollerSchedulingTests {
    private final class IntervalBox {
        var value: Duration = .seconds(10)
    }

    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func poller(_ operation: ScriptedOperation, configure: (inout PollerConfiguration) -> Void = { _ in }) -> SupervisedPoller {
        let sleeper = sleeper
        var configuration = PollerConfiguration(feature: .tasks, interval: .seconds(120), sleep: { try await sleeper.sleep($0) })
        configure(&configuration)
        return SupervisedPoller(configuration: configuration, supervisor: supervisor) { try await operation.run() }
    }

    @Test func theInitialDelayPassesBeforeTheFirstRun() async {
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation) { $0.initialDelay = .seconds(15) }
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(15)])
        #expect(operation.callCount == 0)
        sleeper.wake()
        #expect(await eventually { operation.callCount == 1 && sleeper.durations.count == 2 })
        #expect(sleeper.durations == [.seconds(15), .seconds(120)])
        poller.stop()
    }

    @Test func stoppingDuringTheInitialDelayNeverRuns() async {
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation) { $0.initialDelay = .seconds(15) }
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        poller.stop()
        sleeper.wake()
        await settle()
        #expect(operation.callCount == 0)
    }

    @Test func theIntervalIsReadAgainAfterEveryRun() async {
        let operation = ScriptedOperation([.success(())])
        let box = IntervalBox()
        let poller = poller(operation) { $0.interval = { box.value } }
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        box.value = .seconds(40)
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        #expect(sleeper.durations == [.seconds(10), .seconds(40)])
        poller.stop()
    }

    @Test func theIntervalReflectsWhatTheRunJustChanged() async {
        let box = IntervalBox()
        let sleeper = sleeper
        var configuration = PollerConfiguration(feature: .tasks, interval: { box.value }, sleep: { try await sleeper.sleep($0) })
        configuration.initialDelay = .zero
        let poller = SupervisedPoller(configuration: configuration, supervisor: supervisor) { box.value = .seconds(3) }
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(3)])
        poller.stop()
    }

    @Test func startNowRunsAtOnceForAHealthyFeature() async {
        let operation = ScriptedOperation([.success(())])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { operation.callCount == 1 })
        poller.startNow()
        #expect(await eventually { operation.callCount == 2 })
        poller.stop()
    }

    @Test func startNowWaitsForTheScheduledRetryAfterAFailure() async {
        let operation = ScriptedOperation([.failure(SupervisionTestError.transient)])
        let poller = poller(operation)
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        poller.stop()
        poller.startNow()
        #expect(await eventually { sleeper.durations.count == 2 })
        await settle()
        #expect(operation.callCount == 1)
        #expect(sleeper.durations == [.seconds(30), .seconds(30)])
        poller.stop()
    }

    @Test func everyPollerOfAFeatureRestartsOnResume() async {
        let first = ScriptedOperation([.failure(SupervisionTestError.permanent)])
        let second = ScriptedOperation([.success(())])
        let firstPoller = poller(first)
        let secondPoller = poller(second)
        secondPoller.start()
        firstPoller.start()
        #expect(await eventually { supervisor.health(of: .tasks).isFaulted && sleeper.durations.count == 1 })
        sleeper.wake()
        #expect(await eventually { !firstPoller.isRunning && !secondPoller.isRunning })
        first.replace(with: [.success(())])
        await supervisor.resume(.tasks)
        #expect(await eventually { first.callCount == 2 && second.callCount == 2 })
        firstPoller.stop()
        secondPoller.stop()
    }
}
