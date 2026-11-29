import Foundation
import Testing

@testable import BethCore

@MainActor
struct SessionsStoreTests {
    private func makeStore(home: String) -> SessionsStore {
        let paths = BethSupportPaths(directory: home + "/support")
        let runner = FakeCommandRunner { _ in CommandResult(standardOutput: "") }
        let sources = SessionSources(
            indexer: SessionIndexer(discovery: SessionDiscovery(homeDirectory: home)),
            hookReader: HookEventReader(paths: paths),
            paths: paths,
            processDetector: OpenSessionDetector(runner: runner, defaultConfigPath: home + "/.claude"),
            herdr: nil
        )
        return SessionsStore(sources: sources)
    }

    private func write(_ lines: [String], id: String, home: String, config: String, folder: String) throws {
        let directory = "\(home)/\(config)/projects/\(folder)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: "\(directory)/\(id).jsonl", contents: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    @Test func refreshIndexesAndSearchesAcrossFields() async throws {
        let home = SessionFixtures.makeTemporaryDirectory()
        try write(
            [SessionFixtures.user("Refactor login", cwd: "/work/alpha-service", branch: "feature/login")], id: SessionFixtures.firstId, home: home,
            config: ".claude", folder: "a")
        try write(
            [SessionFixtures.user("Write docs", cwd: "/work/beta", branch: "main")], id: SessionFixtures.secondId, home: home, config: ".claude-work",
            folder: "b")
        let store = makeStore(home: home)
        await store.refreshAll()
        #expect(store.history.count == 2)
        #expect(store.search("login").map(\.id) == [SessionFixtures.firstId])
        #expect(store.search("alpha-service").count == 1)
        #expect(store.search("work").map(\.id) == [SessionFixtures.secondId])
        #expect(store.search("feature").count == 1)
        #expect(store.search("  ").count == 2)
        #expect(store.liveSessions.isEmpty)
        #expect(store.hasLoaded)
        #expect(store.severity.level == .green)
        #expect(store.summaryLine == "No agents running")
    }

    @Test func hookEventsMakeSessionLiveAndTriggerAttention() async throws {
        let home = SessionFixtures.makeTemporaryDirectory()
        try write([SessionFixtures.user("Task", cwd: "/work/alpha")], id: SessionFixtures.firstId, home: home, config: ".claude", folder: "a")
        let store = makeStore(home: home)
        var received: [AttentionEvent] = []
        store.onAttention = { received.append(contentsOf: $0) }
        await store.refreshAll()
        let events = BethSupportPaths(directory: home + "/support").events
        try FileManager.default.createDirectory(atPath: home + "/support", withIntermediateDirectories: true)
        let now = Int(Date().timeIntervalSince1970) + 10
        let line = "\(now)\tNotification\t\(SessionFixtures.firstId)\tpermission_prompt\t\n"
        FileManager.default.createFile(atPath: events, contents: Data(line.utf8))
        await store.refreshAll()
        #expect(store.liveSessions.first?.status == .needsPermission)
        #expect(store.attentionCount == 1)
        #expect(store.severity.level == .red)
        #expect(received.map(\.sessionId) == [SessionFixtures.firstId])
        #expect(store.summaryLine == "1 waiting")
    }
}
