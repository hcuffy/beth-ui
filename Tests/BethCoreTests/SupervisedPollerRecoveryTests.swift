import Testing

@testable import BethCore

@MainActor
struct SupervisedPollerRecoveryTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()

    private func poller(_ operation: ScriptedOperation, interval: Duration = .seconds(120)) -> SupervisedPoller {
        let sleeper = sleeper
        let configuration = PollerConfiguration(feature: .slack, interval: interval, sleep: { try await sleeper.sleep($0) })
        return SupervisedPoller(configuration: configuration, supervisor: supervisor) { try await operation.run() }
    }

    @Test func anOpenBreakerProbesAndRecoversByItself() async {
        let operation = ScriptedOperation([.failure(SupervisionTestError.transient)])
        let poller = poller(operation)
        poller.start()
        for step in 1...5 {
            #expect(await eventually { sleeper.durations.count == step })
            sleeper.wake()
        }
        #expect(await eventually { sleeper.durations.count == 6 && supervisor.health(of: .slack).isFaulted })
        operation.replace(with: [.success(())])
        sleeper.wake()
        #expect(await eventually { supervisor.health(of: .slack) == .running && sleeper.durations.last == .seconds(120) })
        poller.stop()
    }

    @Test func aPermanentFailureDuringAProbeEndsTheProbing() async {
        let operation = ScriptedOperation([.failure(SupervisionTestError.transient)])
        let poller = poller(operation)
        poller.start()
        for step in 1...5 {
            #expect(await eventually { sleeper.durations.count == step })
            if step == 5 { operation.replace(with: [.failure(SupervisionTestError.permanent)]) }
            sleeper.wake()
        }
        #expect(await eventually { !poller.isRunning })
        #expect(supervisor.health(of: .slack).isFaulted)
        #expect(sleeper.durations.count == 5)
    }

    @Test func aRestartedLoopWaitsForTheCancelledRunToEnd() async {
        let sleeper = sleeper
        var activeRuns = 0
        var calls = 0
        var didOverlap = false
        let configuration = PollerConfiguration(feature: .slack, interval: .seconds(120), sleep: { try await sleeper.sleep($0) })
        let poller = SupervisedPoller(configuration: configuration, supervisor: supervisor) {
            calls += 1
            didOverlap = didOverlap || activeRuns > 0
            activeRuns += 1
            if calls == 1 {
                try? await sleeper.sleep(.seconds(1))
                await settle()
            }
            activeRuns -= 1
        }
        poller.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        poller.restart()
        #expect(await eventually { calls == 2 })
        #expect(!didOverlap)
        poller.stop()
    }
}
