import Foundation
import Testing

@testable import BethCore

struct VacationStorageTests {
    private func makeStorage() -> (VacationStorage, BethSupportPaths) {
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-vacation-storage-\(UUID().uuidString)")
        return (VacationStorage(paths: paths), paths)
    }

    @Test func aMissingFileLoadsAnEmptyState() {
        let (storage, _) = makeStorage()
        #expect(storage.load() == VacationState())
    }

    @Test func stateRoundTripsWithPrivatePermissions() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let state = VacationState(
            startedAt: FocusFixtures.started, replied: [VacationRepliedEntry(key: "dm:D000A", repliedAt: FocusFixtures.started)])
        try storage.save(state)
        #expect(storage.load() == state)
        let mode = try FileManager.default.attributesOfItem(atPath: paths.vacation)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func garbageAndNewerVersionsLoadAnEmptyState() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        try "not json".write(toFile: paths.vacation, atomically: true, encoding: .utf8)
        #expect(storage.load() == VacationState())
        try #"{"version":99,"replied":[]}"#.write(toFile: paths.vacation, atomically: true, encoding: .utf8)
        #expect(storage.load() == VacationState())
    }

    @Test func theFileHoldsNoMessageText() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try storage.save(
            VacationState(startedAt: FocusFixtures.started, replied: [VacationRepliedEntry(key: "dm:D000A", repliedAt: FocusFixtures.started)]))
        let text = try String(contentsOfFile: paths.vacation, encoding: .utf8)
        #expect(!text.contains("text"))
        #expect(text.contains("dm:D000A"))
    }
}
