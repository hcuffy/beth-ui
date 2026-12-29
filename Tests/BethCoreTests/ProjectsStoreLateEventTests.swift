import Foundation
import Testing

@testable import BethCore

@MainActor
struct ProjectsStoreLateEventTests {
    @Test func aSymlinkedProjectStillRefreshes() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("beth-link-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        let real = base.appendingPathComponent("elsewhere/real")
        let projects = base.appendingPathComponent("projects")
        try FileManager.default.createDirectory(at: real.appendingPathComponent(".git"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: projects, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: projects.appendingPathComponent("linked"), withDestinationURL: real)
        let log = RequestLog()
        let runner = FakeCommandRunner { request in
            log.record(request)
            return CommandResult(standardOutput: "")
        }
        let store = ProjectsStore(scanner: ProjectScanner(runner: runner), folderPath: projects.path)
        await store.refresh()
        let linked = try #require(store.repositories.first?.path)
        let before = log.requests.count
        await store.refreshRepository(at: linked)
        #expect(log.requests.count > before)
    }

    @Test func lateEventsForTheOldFolderDoNotBringOldProjectsBack() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("beth-late-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        for name in ["first/old", "second/fresh"] {
            try FileManager.default.createDirectory(at: base.appendingPathComponent("\(name)/.git"), withIntermediateDirectories: true)
        }
        let store = ProjectsStore(
            scanner: ProjectScanner(runner: GitFixtures.healthyRunner()), folderPath: base.appendingPathComponent("first").path)
        await store.refresh()
        let oldPath = try #require(store.repositories.first?.path)
        await store.setFolder(path: base.appendingPathComponent("second").path)
        store.stopWatching()
        store.handleChanges([oldPath])
        #expect(await waitUntil { store.changeWorkerCount == 0 })
        #expect(store.repositories.map(\.name) == ["fresh"])
    }
}
