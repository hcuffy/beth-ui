import Foundation
import Testing

@testable import BethCore

struct HooksInstallerSymlinkTests {
    private func makeRoot() -> String {
        SessionFixtures.makeTemporaryDirectory()
    }

    private func makeDirectory(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    private func installer(home: String) -> HooksInstaller {
        HooksInstaller(command: "\"/tmp/Beth/hook.sh\"", homeDirectory: home, now: { Date(timeIntervalSince1970: 1_700_000_000) })
    }

    private func linkedConfig(home: String, target: String) throws -> ConfigDirectory {
        let config = ConfigDirectory(path: home + "/.claude", label: "test", isDefault: false)
        try makeDirectory(config.path)
        try FileManager.default.createSymbolicLink(atPath: config.settingsPath, withDestinationPath: target)
        return config
    }

    @Test func symlinkedSettingsFileIsWrittenThroughAndKeepsItsLink() throws {
        let home = makeRoot()
        try makeDirectory(home + "/dotfiles")
        let target = home + "/dotfiles/settings.json"
        FileManager.default.createFile(atPath: target, contents: Data("{\"model\":\"opus\"}".utf8))
        let config = try linkedConfig(home: home, target: target)
        let preview = try installer(home: home).preview(.install, for: config)
        let realTarget = try #require(realpath(target, nil).map { String(cString: $0) })
        #expect(preview.targetPath == realTarget)
        #expect(preview.targetDescription == "settings.json → \(realTarget)")
        let backup = try #require(preview.backupPath)
        #expect(backup.hasPrefix(realTarget + ".beth-backup-"))
        try installer(home: home).apply(preview)
        let attributes = try FileManager.default.attributesOfItem(atPath: config.settingsPath)
        #expect(attributes[.type] as? FileAttributeType == .typeSymbolicLink)
        #expect(installer(home: home).state(of: config) == .installed)
        #expect(FileManager.default.contents(atPath: backup) == Data("{\"model\":\"opus\"}".utf8))
        #expect(!FileManager.default.fileExists(atPath: config.path + "/settings.json.beth-backup-20231114-221320"))
    }

    @Test func symlinkOutsideHomeIsRefused() throws {
        let home = makeRoot()
        let outside = makeRoot()
        let target = outside + "/settings.json"
        FileManager.default.createFile(atPath: target, contents: Data("{}".utf8))
        let config = try linkedConfig(home: home, target: target)
        #expect(throws: HooksInstallerError.self) { try installer(home: home).preview(.install, for: config) }
        #expect(FileManager.default.contents(atPath: target) == Data("{}".utf8))
    }

    @Test func symlinkToDirectoryOrMissingTargetIsRefused() throws {
        let home = makeRoot()
        try makeDirectory(home + "/dotfiles/dir")
        let directoryConfig = try linkedConfig(home: home, target: home + "/dotfiles/dir")
        #expect(throws: HooksInstallerError.self) { try installer(home: home).preview(.install, for: directoryConfig) }
        let otherHome = makeRoot()
        let missingConfig = try linkedConfig(home: otherHome, target: otherHome + "/dotfiles/missing.json")
        #expect(throws: HooksInstallerError.self) { try installer(home: otherHome).preview(.install, for: missingConfig) }
    }

    @Test func applyRefusesWhenTheLinkChangedAfterPreview() throws {
        let home = makeRoot()
        try makeDirectory(home + "/dotfiles")
        let first = home + "/dotfiles/a.json"
        let second = home + "/dotfiles/b.json"
        FileManager.default.createFile(atPath: first, contents: Data("{}".utf8))
        FileManager.default.createFile(atPath: second, contents: Data("{}".utf8))
        let config = try linkedConfig(home: home, target: first)
        let preview = try installer(home: home).preview(.install, for: config)
        try FileManager.default.removeItem(atPath: config.settingsPath)
        try FileManager.default.createSymbolicLink(atPath: config.settingsPath, withDestinationPath: second)
        #expect(throws: HooksInstallerError.changedSinceReview) { try installer(home: home).apply(preview) }
        #expect(FileManager.default.contents(atPath: second) == Data("{}".utf8))
    }
}
