import Foundation
import Testing

@testable import BethCore

struct HooksInstallerHomeBoundaryTests {
    private func makeHome() throws -> String {
        let path = SessionFixtures.makeTemporaryDirectory()
        return try #require(realpath(path, nil).map { String(cString: $0) })
    }

    private func installer(home: String) -> HooksInstaller {
        HooksInstaller(command: "\"/tmp/Beth/hook.sh\"", homeDirectory: home, now: { Date(timeIntervalSince1970: 1_700_000_000) })
    }

    private func directory(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    @Test func aFolderOutsideHomeIsRefused() throws {
        let home = try makeHome()
        let outside = try makeHome()
        let config = ConfigDirectory(path: outside, label: "outside", isDefault: false)
        #expect(throws: HooksInstallerError.self) { try installer(home: home).preview(.install, for: config) }
        #expect(!FileManager.default.fileExists(atPath: outside + "/settings.json"))
    }

    @Test func aSymlinkedFolderPointingOutsideHomeIsRefused() throws {
        let home = try makeHome()
        let outside = try makeHome()
        try FileManager.default.createSymbolicLink(atPath: home + "/.claude-x", withDestinationPath: outside)
        FileManager.default.createFile(atPath: outside + "/settings.json", contents: Data("{}".utf8))
        let config = ConfigDirectory(path: home + "/.claude-x", label: "x", isDefault: false)
        #expect(throws: HooksInstallerError.self) { try installer(home: home).preview(.install, for: config) }
        #expect(FileManager.default.contents(atPath: outside + "/settings.json") == Data("{}".utf8))
    }

    @Test func aSymlinkedFolderThatLandsOutsideHomeIsRefusedForANewFile() throws {
        let home = try makeHome()
        let outside = try makeHome()
        try FileManager.default.createSymbolicLink(atPath: home + "/.claude-x", withDestinationPath: outside)
        let config = ConfigDirectory(path: home + "/.claude-x", label: "x", isDefault: false)
        #expect(throws: HooksInstallerError.self) { try installer(home: home).preview(.install, for: config) }
    }

    @Test func applyRefusesWhenTheFolderWasSwappedForALinkAfterPreview() throws {
        let home = try makeHome()
        let outside = try makeHome()
        try directory(home + "/.claude-x")
        let config = ConfigDirectory(path: home + "/.claude-x", label: "x", isDefault: false)
        let preview = try installer(home: home).preview(.install, for: config)
        try FileManager.default.removeItem(atPath: home + "/.claude-x")
        try FileManager.default.createSymbolicLink(atPath: home + "/.claude-x", withDestinationPath: outside)
        #expect(throws: HooksInstallerError.self) { try installer(home: home).apply(preview) }
        #expect(!FileManager.default.fileExists(atPath: outside + "/settings.json"))
    }

    @Test func normalHomeFoldersAreAccepted() throws {
        let home = try makeHome()
        for name in [".claude", ".claude-work"] {
            try directory(home + "/" + name)
            let config = ConfigDirectory(path: home + "/" + name, label: name, isDefault: name == ".claude")
            let preview = try installer(home: home).preview(.install, for: config)
            try installer(home: home).apply(preview)
            #expect(installer(home: home).state(of: config) == .installed)
        }
    }

    @Test func aSymlinkedFolderInsideHomeIsAccepted() throws {
        let home = try makeHome()
        try directory(home + "/dotfiles/claude")
        try FileManager.default.createSymbolicLink(atPath: home + "/.claude-y", withDestinationPath: home + "/dotfiles/claude")
        let config = ConfigDirectory(path: home + "/.claude-y", label: "y", isDefault: false)
        let preview = try installer(home: home).preview(.install, for: config)
        #expect(preview.targetPath == home + "/dotfiles/claude/settings.json")
        try installer(home: home).apply(preview)
        #expect(installer(home: home).state(of: config) == .installed)
    }
}
