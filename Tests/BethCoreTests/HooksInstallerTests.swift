import Foundation
import Testing

@testable import BethCore

struct HooksInstallerTests {
    private func makeConfig() -> ConfigDirectory {
        ConfigDirectory(path: SessionFixtures.makeTemporaryDirectory(), label: "test", isDefault: false)
    }

    private func installer() -> HooksInstaller {
        HooksInstaller(command: "\"/tmp/Beth/hook.sh\"", homeDirectory: NSTemporaryDirectory(), now: { Date(timeIntervalSince1970: 1_700_000_000) })
    }

    @Test func applyBacksUpWritesAndKeepsPermissions() throws {
        let config = makeConfig()
        FileManager.default.createFile(
            atPath: config.settingsPath, contents: Data("{\"model\":\"opus\"}".utf8), attributes: [.posixPermissions: 0o600])
        let preview = try installer().preview(.install, for: config)
        let backup = try #require(preview.backupPath)
        #expect(backup.contains("settings.json.beth-backup-2023"))
        try installer().apply(preview)
        #expect(FileManager.default.contents(atPath: backup) == Data("{\"model\":\"opus\"}".utf8))
        #expect(installer().state(of: config) == .installed)
        let mode = (try FileManager.default.attributesOfItem(atPath: config.settingsPath))[.posixPermissions] as? Int
        #expect(mode == 0o600)
        let removal = try installer().preview(.remove, for: config)
        try installer().apply(removal)
        #expect(installer().state(of: config) == .notInstalled)
    }

    @Test func missingSettingsFileIsCreatedWithoutBackup() throws {
        let config = makeConfig()
        let preview = try installer().preview(.install, for: config)
        #expect(preview.backupPath == nil)
        try installer().apply(preview)
        #expect(installer().state(of: config) == .installed)
    }

    @Test func applyRefusesWhenFileChangedAfterPreview() throws {
        let config = makeConfig()
        FileManager.default.createFile(atPath: config.settingsPath, contents: Data("{}".utf8))
        let preview = try installer().preview(.install, for: config)
        FileManager.default.createFile(atPath: config.settingsPath, contents: Data("{\"model\":\"x\"}".utf8))
        #expect(throws: HooksInstallerError.changedSinceReview) { try installer().apply(preview) }
    }

    @Test func unreadableFileIsNotTouched() throws {
        let config = makeConfig()
        FileManager.default.createFile(atPath: config.settingsPath, contents: Data("{ broken".utf8))
        #expect(throws: HooksInstallerError.self) { try installer().preview(.install, for: config) }
        #expect(FileManager.default.contents(atPath: config.settingsPath) == Data("{ broken".utf8))
    }
}
