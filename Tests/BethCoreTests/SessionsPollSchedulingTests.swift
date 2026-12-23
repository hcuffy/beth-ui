import Foundation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct SessionsPollSchedulingTests {
    private final class RunnerState: Sendable {
        private let counts = Mutex([String: Int]())
        let herdrFails = Mutex(false)

        func record(_ executable: String) { counts.withLock { $0[executable, default: 0] += 1 } }
        func count(_ executable: String) -> Int { counts.withLock { $0[executable] ?? 0 } }
    }

    private let sleeper = FakeSleeper()
    private let state = RunnerState()
    private let supervisor = makeSupervisor()

    private func makeStore(supervisor: FeatureSupervisor? = nil) -> SessionsStore {
        let home = SessionFixtures.makeTemporaryDirectory()
        let paths = BethSupportPaths(directory: home + "/support")
        let state = state
        let runner = FakeCommandRunner { request in
            state.record(request.executable)
            if request.executable == "/example/herdr", state.herdrFails.withLock({ $0 }) {
                throw CommandRunnerError.launchFailed("herdr is not running")
            }
            return CommandResult(standardOutput: "")
        }
        let sources = SessionSources(
            indexer: SessionIndexer(discovery: SessionDiscovery(homeDirectory: home)),
            hookReader: HookEventReader(paths: paths),
            paths: paths,
            processDetector: OpenSessionDetector(runner: runner, defaultConfigPath: home + "/.claude"),
            herdr: HerdrClient(executable: "/example/herdr", runner: runner)
        )
        let sleeper = sleeper
        return SessionsStore(
            sources: sources, supervision: SessionsSupervision(supervisor: supervisor ?? self.supervisor, sleep: { try await sleeper.sleep($0) }))
    }

    @Test func theProcessPollSleepsTenSecondsBetweenRuns() async {
        let store = makeStore()
        store.apply(SessionMonitoring(watchesProcesses: true, usesHerdr: false))
        store.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(10)])
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        #expect(state.count("/example/herdr") == 0)
        store.stop()
    }

    @Test func herdrBacksOffToThirtySecondsWhileItFailsAndReturnsToThreeWhenItWorks() async {
        state.herdrFails.withLock { $0 = true }
        let store = makeStore()
        store.apply(SessionMonitoring(watchesProcesses: false, usesHerdr: true))
        store.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        state.herdrFails.withLock { $0 = false }
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 3 })
        #expect(sleeper.durations == [.seconds(30), .seconds(30), .seconds(3)])
        #expect(supervisor.health(of: .sessions) == .running)
        store.stop()
    }

    @Test func herdrFailingForAWhileNeverStopsTheSessionsFeature() async {
        state.herdrFails.withLock { $0 = true }
        let store = makeStore()
        store.apply(SessionMonitoring(watchesProcesses: false, usesHerdr: true))
        store.start()
        for step in 1...8 {
            #expect(await eventually { sleeper.durations.count == step })
            sleeper.wake()
        }
        #expect(supervisor.health(of: .sessions) == .running)
        #expect(Set(sleeper.durations) == [.seconds(30)])
        store.stop()
    }

    @Test func turningProcessWatchingOffStopsItsPoller() async {
        let store = makeStore()
        store.apply(SessionMonitoring(watchesProcesses: true, usesHerdr: false))
        store.start()
        #expect(await eventually { sleeper.durations.count == 1 })
        store.apply(SessionMonitoring(watchesProcesses: false, usesHerdr: false))
        sleeper.wake()
        await settle()
        #expect(state.count("/bin/ps") == 1)
        store.stop()
    }

    @Test func aQuarantinedSessionsFeatureNeverPolls() async {
        let store = makeStore(supervisor: makeSupervisor(failedStarts: 3, during: .sessions))
        store.start()
        await settle()
        #expect(state.count("/bin/ps") == 0)
        #expect(state.count("/example/herdr") == 0)
        #expect(sleeper.durations.isEmpty)
        store.stop()
    }

    @Test func sessionsAppearInTheWatchedList() {
        _ = makeStore()
        #expect(supervisor.supervisedFeatures.contains(.sessions))
    }
}
