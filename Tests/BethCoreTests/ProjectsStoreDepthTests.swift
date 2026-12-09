import BethCore
import Foundation
import Testing

@MainActor
struct ProjectsStoreDepthTests {
    private func makeDefaults() throws -> UserDefaults {
        let suite = "beth-depth-\(UUID().uuidString)"
        return try #require(UserDefaults(suiteName: suite))
    }

    @Test func preferenceDefaultsToOneAndClamps() throws {
        let preferences = ProjectPreferences(userDefaults: try makeDefaults())
        #expect(preferences.scanDepth == 1)
        preferences.scanDepth = 9
        #expect(preferences.scanDepth == 3)
        preferences.scanDepth = -4
        #expect(preferences.scanDepth == 1)
    }

    @Test func preferencePersists() throws {
        let defaults = try makeDefaults()
        ProjectPreferences(userDefaults: defaults).scanDepth = 2
        #expect(ProjectPreferences(userDefaults: defaults).scanDepth == 2)
    }

    @Test func scanDeeperFindsNestedRepositoryUpToThree() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-store-depth-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("org/api/.git"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let preferences = ProjectPreferences(userDefaults: try makeDefaults())
        let store = ProjectsStore(scanner: ProjectScanner(runner: GitFixtures.healthyRunner()), folderPath: root.path, preferences: preferences)
        await store.refresh()
        #expect(store.repositories.isEmpty)
        #expect(store.canScanDeeper)
        await store.scanDeeper()
        #expect(store.repositories.map(\.name) == ["api"])
        #expect(preferences.scanDepth == 2)
        await store.scanDeeper()
        #expect(store.scanDepth == 3)
        #expect(!store.canScanDeeper)
        await store.scanDeeper()
        #expect(store.scanDepth == 3)
    }
}
