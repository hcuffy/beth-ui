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

    private let installer = UpdateInstaller(verifySignature: { _ in true })

    private func makeStaged(at url: URL, marker: String = "new") throws -> StagedUpdate {
        try makeApp(at: url, marker: marker)
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "example.beth", "CFBundleShortVersionString": "0.2.0"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"))
        return try StagedUpdate(app: url, version: try #require(AppVersion("0.2.0")), bundleIdentifier: "example.beth")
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
        let update = try makeStaged(at: staged)
        try installer.install(staged: update, over: target, backupDirectory: backup)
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
        let update = try makeStaged(at: staged)
        try makeApp(at: backup.appendingPathComponent("Beth.app"), marker: "older")
        try installer.install(staged: update, over: target, backupDirectory: backup)
        #expect(marker(of: backup.appendingPathComponent("Beth.app")) == "old")
    }

    @Test func refusesWhenTheStagedAppIsMissingAndTouchesNothing() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        try makeApp(at: target, marker: "old")
        let update = try makeStaged(at: root.appendingPathComponent("missing.app"))
        try FileManager.default.removeItem(at: update.app)
        #expect(throws: UpdateError.self) {
            try installer.install(staged: update, over: target, backupDirectory: root.appendingPathComponent("previous"))
        }
        #expect(marker(of: target) == "old")
    }

    @Test func refusesTranslocatedAndNonAppTargets() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        let update = try makeStaged(at: staged)
        let translocated = root.appendingPathComponent("AppTranslocation/abc/d/Beth.app", isDirectory: true)
        try makeApp(at: translocated, marker: "old")
        let plain = root.appendingPathComponent("folder", isDirectory: true)
        try makeApp(at: plain, marker: "old")
        for target in [translocated, plain] {
            #expect(throws: UpdateError.self) {
                try installer.install(staged: update, over: target, backupDirectory: root.appendingPathComponent("previous"))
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
        let update = try makeStaged(at: staged)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        #expect(throws: UpdateError.self) {
            try installer.install(staged: update, over: target, backupDirectory: root.appendingPathComponent("previous"))
        }
        #expect(marker(of: target) == "old")
    }

    @Test func theAppStaysInPlaceUntilTheSwap() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        try makeApp(at: target, marker: "old")
        let update = try makeStaged(at: staged)
        let seen = Mutex<String?>(nil)
        let installer = UpdateInstaller(
            verifySignature: { _ in true },
            exchange: { _, destination in
                seen.withLock { $0 = try? String(contentsOf: destination.appendingPathComponent("marker.txt"), encoding: .utf8) }
                return false
            })
        let backup = root.appendingPathComponent("previous", isDirectory: true)
        try installer.install(staged: update, over: target, backupDirectory: backup)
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
        let update = try makeStaged(at: staged)
        let installer = UpdateInstaller(
            verifySignature: { _ in true },
            exchange: { incoming, _ in
                try? FileManager.default.removeItem(at: incoming)
                return false
            })
        #expect(throws: UpdateError.self) {
            try installer.install(staged: update, over: target, backupDirectory: root.appendingPathComponent("previous"))
        }
        #expect(marker(of: target) == "old")
    }

    @Test(arguments: ["contents", "extraFile", "signature", "identifier"])
    func refusesAStagedAppThatNoLongerPassesTheChecks(change: String) throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        try makeApp(at: target, marker: "old")
        var update = try makeStaged(at: staged)
        switch change {
        case "contents": try Data("tampered".utf8).write(to: staged.appendingPathComponent("marker.txt"))
        case "extraFile": try Data("x".utf8).write(to: staged.appendingPathComponent("extra"))
        case "identifier": update = try StagedUpdate(app: staged, version: update.version, bundleIdentifier: "example.other")
        default: break
        }
        let checking = UpdateInstaller(verifySignature: { _ in change != "signature" })
        #expect(throws: UpdateError.self) {
            try checking.install(staged: update, over: target, backupDirectory: root.appendingPathComponent("previous"))
        }
        #expect(marker(of: target) == "old")
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path) == ["Beth.app"])
    }

    @Test func theRealSignatureCheckRefusesAnUnsignedFolder() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        let staged = root.appendingPathComponent("staging/Beth.app", isDirectory: true)
        try makeApp(at: target, marker: "old")
        let update = try makeStaged(at: staged)
        #expect(throws: UpdateError.self) {
            try UpdateInstaller().install(staged: update, over: target, backupDirectory: root.appendingPathComponent("previous"))
        }
        #expect(marker(of: target) == "old")
    }
}
