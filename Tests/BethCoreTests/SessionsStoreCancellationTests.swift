import Foundation
import Testing

@testable import BethCore

private actor DetectionGate {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private(set) var entered = 0
    private var isOpen = false

    func pass() async {
        entered += 1
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

private struct SuspendingRunner: CommandRunner {
    let gate: DetectionGate
    let listing: String

    func run(_ request: CommandRequest) async throws -> CommandResult {
        guard request.executable == "/bin/ps", request.arguments.first == "-axo" else { return CommandResult(standardOutput: "") }
        await gate.pass()
        return CommandResult(standardOutput: listing)
    }
}

@MainActor
struct SessionsStoreCancellationTests {
    @Test func aDetectionFinishingAfterMonitoringWasSwitchedOffIsDiscarded() async throws {
        let home = SessionFixtures.makeTemporaryDirectory()
        let directory = home + "/.claude/projects/a"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let line = SessionFixtures.user("Refactor login", cwd: "/work/alpha", branch: "main")
        FileManager.default.createFile(atPath: "\(directory)/\(SessionFixtures.firstId).jsonl", contents: Data((line + "\n").utf8))
        let gate = DetectionGate()
        let runner = SuspendingRunner(gate: gate, listing: "  101 05:30 claude --resume \(SessionFixtures.firstId)\n")
        let paths = BethSupportPaths(directory: home + "/support")
        let sources = SessionSources(
            indexer: SessionIndexer(discovery: SessionDiscovery(homeDirectory: home)),
            hookReader: HookEventReader(paths: paths),
            paths: paths,
            processDetector: OpenSessionDetector(runner: runner, defaultConfigPath: home + "/.claude"),
            herdr: nil
        )
        let store = SessionsStore(sources: sources)
        await store.refreshAll()
        store.start()
        for _ in 0..<100 where await gate.entered == 0 { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(await gate.entered == 1)
        store.apply(SessionMonitoring(watchesProcesses: false, usesHerdr: false))
        await gate.open()
        try? await Task.sleep(for: .milliseconds(300))
        #expect(store.liveSessions.isEmpty)
        #expect(store.history.map(\.id) == [SessionFixtures.firstId])
        store.stop()
    }
}
