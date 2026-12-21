import Foundation
import Synchronization
import Testing

@testable import BethCore

struct UpdateInstallerTests {
    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-installer-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeApp(at url: URL, marker: String) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data(marker.utf8).write(to: url.appendingPathComponent("marker.txt"))
    }

    private func marker(of url: URL) -> String? {
        (try? Data(contentsOf: url.appendingPathComponent("marker.txt"))).map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func replacesTheAppAndKeepsTheOldOneAsBackup() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        let backup = root.appendingPathComponent("previous", isDirectory: true)
        try makeApp(at: target, marker: "old")
        try makeApp(at: staged, marker: "new")
        try UpdateInstaller().install(staged: staged, over: target, backupDirectory: backup)
        #expect(marker(of: target) == "new")
        #expect(marker(of: backup.appendingPathComponent("Beth.app")) == "old")
        #expect(!FileManager.default.fileExists(atPath: staged.path))
    }

    @Test func replacesAnEarlierBackup() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        let backup = root.appendingPathComponent("previous", isDirectory: true)
        try makeApp(at: target, marker: "old")
        try makeApp(at: staged, marker: "new")
        try makeApp(at: backup.appendingPathComponent("Beth.app"), marker: "older")
        try UpdateInstaller().install(staged: staged, over: target, backupDirectory: backup)
        #expect(marker(of: backup.appendingPathComponent("Beth.app")) == "old")
    }

    @Test func refusesWhenTheStagedAppIsMissingAndTouchesNothing() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        try makeApp(at: target, marker: "old")
        #expect(throws: UpdateError.self) {
            try UpdateInstaller().install(
                staged: root.appendingPathComponent("missing.app"), over: target, backupDirectory: root.appendingPathComponent("previous"))
        }
        #expect(marker(of: target) == "old")
    }

    @Test func refusesTranslocatedAndNonAppTargets() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        try makeApp(at: staged, marker: "new")
        let translocated = root.appendingPathComponent("AppTranslocation/abc/d/Beth.app", isDirectory: true)
        try makeApp(at: translocated, marker: "old")
        let plain = root.appendingPathComponent("folder", isDirectory: true)
        try makeApp(at: plain, marker: "old")
        for target in [translocated, plain] {
            #expect(throws: UpdateError.self) {
                try UpdateInstaller().install(staged: staged, over: target, backupDirectory: root.appendingPathComponent("previous"))
            }
        }
    }

    @Test func refusesAFolderThatIsNotWritable() throws {
        let root = try makeRoot()
        let locked = root.appendingPathComponent("locked", isDirectory: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
            try? FileManager.default.removeItem(at: root)
        }
        let target = locked.appendingPathComponent("Beth.app", isDirectory: true)
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        try makeApp(at: target, marker: "old")
        try makeApp(at: staged, marker: "new")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        #expect(throws: UpdateError.self) {
            try UpdateInstaller().install(staged: staged, over: target, backupDirectory: root.appendingPathComponent("previous"))
        }
        #expect(marker(of: target) == "old")
    }

    @Test func theAppStaysInPlaceUntilTheSwap() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        try makeApp(at: target, marker: "old")
        try makeApp(at: staged, marker: "new")
        let seen = Mutex<String?>(nil)
        let installer = UpdateInstaller { _, destination in
            seen.withLock { $0 = try? String(contentsOf: destination.appendingPathComponent("marker.txt"), encoding: .utf8) }
            return false
        }
        let backup = root.appendingPathComponent("previous", isDirectory: true)
        try installer.install(staged: staged, over: target, backupDirectory: backup)
        #expect(seen.withLock { $0 } == "old")
        #expect(marker(of: target) == "new")
        #expect(marker(of: backup.appendingPathComponent("Beth.app")) == "old")
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path) == ["Beth.app"])
    }

    @Test func aFailedSwapKeepsTheOldApp() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        try makeApp(at: target, marker: "old")
        try makeApp(at: staged, marker: "new")
        let installer = UpdateInstaller { incoming, _ in
            try? FileManager.default.removeItem(at: incoming)
            return false
        }
        #expect(throws: UpdateError.self) {
            try installer.install(staged: staged, over: target, backupDirectory: root.appendingPathComponent("previous"))
        }
        #expect(marker(of: target) == "old")
    }
}
