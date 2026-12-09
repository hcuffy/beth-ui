import Foundation
import Testing

@testable import BethCore

private final class CallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []

    func record(_ executable: String) {
        lock.lock()
        values.append(executable)
        lock.unlock()
    }

    func count(for executable: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return values.filter { $0 == executable }.count
    }
}

@MainActor
struct SessionsStoreMonitoringTests {
    private func makeStore(counter: CallCounter) -> SessionsStore {
        let home = SessionFixtures.makeTemporaryDirectory()
        let paths = BethSupportPaths(directory: home + "/support")
        let runner = FakeCommandRunner { request in
            counter.record(request.executable)
            return CommandResult(standardOutput: "")
        }
        let sources = SessionSources(
            indexer: SessionIndexer(discovery: SessionDiscovery(homeDirectory: home)),
            hookReader: HookEventReader(paths: paths),
            paths: paths,
            processDetector: OpenSessionDetector(runner: runner, defaultConfigPath: home + "/.claude"),
            herdr: HerdrClient(executable: "/example/herdr", runner: runner)
        )
        return SessionsStore(sources: sources)
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
    }

    @Test func offSwitchesStopAllPolling() async {
        let counter = CallCounter()
        let store = makeStore(counter: counter)
        store.apply(SessionMonitoring(watchesProcesses: false, usesHerdr: false))
        store.start()
        await store.refreshAll()
        try? await Task.sleep(for: .milliseconds(200))
        #expect(counter.count(for: "/example/herdr") == 0)
        #expect(counter.count(for: "/bin/ps") == 0)
        #expect(store.hasLoaded)
        #expect(store.herdr == nil)
        store.stop()
    }

    @Test func herdrPollRunsWhenOnAndStopsWhenSwitchedOff() async {
        let counter = CallCounter()
        let store = makeStore(counter: counter)
        store.start()
        await waitUntil { counter.count(for: "/example/herdr") > 0 }
        #expect(counter.count(for: "/example/herdr") > 0)
        store.apply(SessionMonitoring(watchesProcesses: true, usesHerdr: false))
        let before = counter.count(for: "/example/herdr")
        try? await Task.sleep(for: .milliseconds(200))
        #expect(counter.count(for: "/example/herdr") == before)
        #expect(store.herdr == nil)
        store.stop()
    }

    @Test func turningProcessWatchBackOnPollsAgain() async {
        let counter = CallCounter()
        let store = makeStore(counter: counter)
        store.apply(SessionMonitoring(watchesProcesses: false, usesHerdr: false))
        store.start()
        try? await Task.sleep(for: .milliseconds(100))
        store.apply(.all)
        await waitUntil { counter.count(for: "/example/herdr") > 0 && counter.count(for: "/bin/ps") > 0 }
        #expect(counter.count(for: "/example/herdr") > 0)
        #expect(counter.count(for: "/bin/ps") > 0)
        store.stop()
    }
}
