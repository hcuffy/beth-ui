import Foundation
import Testing

@testable import BethCore

@MainActor
struct ProjectsStoreLateEventTests {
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
