import Foundation
import Testing

@testable import BethCore

struct VacationStorageTests {
    private func makeStorage() -> (VacationStorage, BethSupportPaths) {
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-vacation-storage-\(UUID().uuidString)")
        return (VacationStorage(paths: paths), paths)
    }

    @Test func aMissingFileLoadsAnEmptyState() throws {
        let (storage, _) = makeStorage()
        #expect(try storage.load() == VacationState())
    }

    @Test func stateRoundTripsWithPrivatePermissions() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let state = VacationState(
            startedAt: FocusFixtures.started, replied: [VacationRepliedEntry(key: "dm:D000A", repliedAt: FocusFixtures.started)])
        try storage.save(state)
        #expect(try storage.load() == state)
        let mode = try FileManager.default.attributesOfItem(atPath: paths.vacation)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func garbageAndNewerVersionsAreRefusedAndKept() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        for (content, problem) in [("not json", StoredFileProblem.damaged), (#"{"version":99,"replied":[]}"#, .newerVersion)] {
            try content.write(toFile: paths.vacation, atomically: true, encoding: .utf8)
            #expect(throws: problem) { try storage.load() }
            #expect(throws: problem) { try storage.save(VacationState()) }
            #expect(try String(contentsOfFile: paths.vacation, encoding: .utf8) == content)
        }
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
