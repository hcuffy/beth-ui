import Foundation
import Testing

@testable import BethCore

struct FocusPendingStorageTests {
    private func makeStorage() -> (FocusPendingStorage, BethSupportPaths) {
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-focus-" + UUID().uuidString)
        return (FocusPendingStorage(paths: paths), paths)
    }

    @Test func stateRoundTrips() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        var entry = FocusFixtures.entry()
        entry.lastNudgedAt = FocusFixtures.started.addingTimeInterval(60)
        let state = FocusPendingState(focusStartedAt: FocusFixtures.started, teamId: "T000", entries: [entry])
        try storage.save(state)
        #expect(storage.load() == state)
    }

    @Test func fileAndFolderAreOwnerOnly() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try storage.save(FocusPendingState(entries: [FocusFixtures.entry()]))
        let file = try FileManager.default.attributesOfItem(atPath: paths.focusPending)[.posixPermissions] as? Int
        let folder = try FileManager.default.attributesOfItem(atPath: paths.directory)[.posixPermissions] as? Int
        #expect(file == 0o600)
        #expect(folder == 0o700)
    }

    @Test func missingAndCorruptFilesLoadEmpty() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        #expect(storage.load() == FocusPendingState())
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        try "not json".write(toFile: paths.focusPending, atomically: true, encoding: .utf8)
        #expect(storage.load() == FocusPendingState())
    }

    @Test func aNewerVersionLoadsEmpty() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try FileManager.default.createDirectory(atPath: paths.directory, withIntermediateDirectories: true)
        try #"{"version":99,"entries":[]}"#.write(toFile: paths.focusPending, atomically: true, encoding: .utf8)
        #expect(storage.load() == FocusPendingState())
    }

    @Test func theFileHoldsNoMessageText() throws {
        let (storage, paths) = makeStorage()
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try storage.save(FocusPendingState(entries: [FocusFixtures.entry()]))
        let text = try String(contentsOfFile: paths.focusPending, encoding: .utf8)
        let keys = Set(text.components(separatedBy: "\"").filter { $0.allSatisfy { $0.isLetter } && !$0.isEmpty })
        #expect(!keys.contains("text"))
        #expect(!keys.contains("preview"))
        #expect(!keys.contains("message"))
        #expect(text.contains("incomingMessageTs"))
    }
}
