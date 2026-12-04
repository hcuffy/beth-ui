import Foundation
import Synchronization
import Testing

@testable import BethCore

final class FakeUninstallSystem: UninstallSystem {
    private let calls = Mutex<[String]>([])
    let loginItemEnabled: Bool
    let certificatePresent: Bool
    let failingCall: String?

    init(loginItemEnabled: Bool = true, certificatePresent: Bool = true, failingCall: String? = nil) {
        self.loginItemEnabled = loginItemEnabled
        self.certificatePresent = certificatePresent
        self.failingCall = failingCall
    }

    var recordedCalls: [String] { calls.withLock { $0 } }

    private func record(_ call: String) throws(UninstallSystemError) {
        calls.withLock { $0.append(call) }
        if call == failingCall { throw .failed("\(call) failed") }
    }

    func isLoginItemEnabled() -> Bool { loginItemEnabled }

    func unregisterLoginItem() throws(UninstallSystemError) { try record("unregisterLoginItem") }

    func hasSigningCertificate() -> Bool { certificatePresent }

    func removeSigningCertificate() throws(UninstallSystemError) { try record("removeSigningCertificate") }

    func resetPrivacyPermissions(bundleIdentifier: String) async throws(UninstallSystemError) {
        try record("resetPrivacyPermissions:" + bundleIdentifier)
    }

    func removePreferences(bundleIdentifier: String) { try? record("removePreferences:" + bundleIdentifier) }

    func moveToTrash(path: String) throws(UninstallSystemError) { try record("moveToTrash:" + path) }
}

struct UninstallHome {
    static let bundleIdentifier = "io.example.beth"

    let home: String
    let environment: UninstallEnvironment

    init() {
        home = SessionFixtures.makeTemporaryDirectory()
        environment = UninstallEnvironment(
            homeDirectory: home, bundleIdentifier: Self.bundleIdentifier, applicationPath: home + "/Applications/Beth.app")
    }

    var claudeSettingsPath: String { home + "/.claude/settings.json" }

    func write(_ text: String, to path: String) {
        try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: path, contents: Data(text.utf8))
    }

    func exists(_ path: String) -> Bool {
        UninstallFileRemover.exists(path)
    }

    func populate() throws {
        let support = environment.supportPaths
        write("#!/bin/sh\n", to: support.hookScript)
        write("1\tStop\t\t\t\n", to: support.events)
        write("[]", to: support.customAccounts)
        write("{}", to: support.directory + "/backups/abc/20260101-000000/file.swift")
        write("cache", to: environment.cachesPath + "/Cache.db")
        write("cookies", to: environment.httpStoragesPath + "/httpstorages.sqlite")
        write("state", to: environment.savedApplicationStatePath + "/windows.plist")
        write("plist", to: environment.preferencesPath)
        write("export PATH=\"$PATH:/Applications/Beth.app/Contents/Helpers\"\n", to: home + "/.zprofile")
        write("old", to: home + "/.zprofile.beth-backup-20260101-000000")
        write("user", to: home + "/.claude/settings.json.beth-backup-20260101-000000")
        let userHooks = """
            {"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/local/bin/notify"}]}]}}
            """
        write(userHooks, to: claudeSettingsPath)
        let installer = UninstallInventory(environment: environment, system: FakeUninstallSystem()).hooksInstaller
        let config = ConfigDirectory(path: home + "/.claude", label: "default", isDefault: true)
        try installer.apply(try installer.preview(.install, for: config))
        try FileManager.default.createDirectory(atPath: home + "/.local/bin", withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            atPath: environment.commandLinkPath, withDestinationPath: "/Applications/Beth.app/Contents/Helpers/beth")
    }

    func settingsObject() throws -> [String: Any] {
        let data = try #require(FileManager.default.contents(atPath: claudeSettingsPath))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
