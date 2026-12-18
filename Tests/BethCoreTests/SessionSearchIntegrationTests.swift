import BethCore
import Foundation
import Testing

@testable import BethCore

@MainActor
struct SessionSearchIntegrationTests {
    private func makeStore(home: String) -> SessionsStore {
        let paths = BethSupportPaths(directory: home + "/support")
        let sources = SessionSources(
            indexer: SessionIndexer(discovery: SessionDiscovery(homeDirectory: home)),
            hookReader: HookEventReader(paths: paths),
            paths: paths,
            processDetector: OpenSessionDetector(
                runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }, defaultConfigPath: home + "/.claude"),
            herdr: nil
        )
        return SessionsStore(sources: sources)
    }

    private func write(id: String, home: String, config: String, ageInDays: Double = 0) throws {
        let directory = "\(home)/\(config)/projects/a"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = "\(directory)/\(id).jsonl"
        SessionSearchFixtures.write(SessionSearchFixtures.conversation, to: path)
        let date = Date().addingTimeInterval(-ageInDays * 86400)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: path)
    }

    private func found(_ query: String, in store: SessionsStore) async -> [String] {
        let model = SessionSearchModel(searcher: SessionContentIndex(), pause: .zero)
        await model.run(query: query, in: store.history)
        return model.results?.hits.map(\.sessionId) ?? []
    }

    @Test func searchCoversEveryConfigFolderAndSkipsSessionsOlderThanThirtyDays() async throws {
        let home = SessionFixtures.makeTemporaryDirectory()
        try write(id: SessionFixtures.firstId, home: home, config: ".claude")
        try write(id: SessionFixtures.secondId, home: home, config: ".claude-work")
        try write(id: SessionFixtures.thirdId, home: home, config: ".claude", ageInDays: 45)
        let store = makeStore(home: home)
        await store.refreshAll()
        let ids = await found("zebra", in: store)
        #expect(Set(ids) == [SessionFixtures.firstId, SessionFixtures.secondId])
    }

    @Test func searchFindsLiveAndPastSessionsAlike() async throws {
        let home = SessionFixtures.makeTemporaryDirectory()
        try write(id: SessionFixtures.firstId, home: home, config: ".claude")
        try write(id: SessionFixtures.secondId, home: home, config: ".claude")
        let paths = BethSupportPaths(directory: home + "/support")
        try FileManager.default.createDirectory(atPath: home + "/support", withIntermediateDirectories: true)
        let stamp = Int(Date().timeIntervalSince1970) + 10
        FileManager.default.createFile(
            atPath: paths.events, contents: Data("\(stamp)\tNotification\t\(SessionFixtures.firstId)\tpermission_prompt\t\n".utf8))
        let store = makeStore(home: home)
        await store.refreshAll()
        #expect(store.liveSessions.map(\.id) == [SessionFixtures.firstId])
        #expect(Set(await found("unicorn", in: store)) == [SessionFixtures.firstId, SessionFixtures.secondId])
    }
}
