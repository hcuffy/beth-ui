import Foundation
import Testing

@testable import BethCore

struct SettingsResetBackupTests {
    private let domain = "beth.tests.reset.\(UUID().uuidString)"
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private var reset: SettingsReset {
        SettingsReset(domain: domain, paths: BethSupportPaths(directory: directory.path))
    }

    private func cleanUp() {
        UserDefaults.standard.removePersistentDomain(forName: domain)
        try? FileManager.default.removeItem(at: directory)
    }

    @Test func savesACopyAndRemovesTheSettings() throws {
        defer { cleanUp() }
        UserDefaults.standard.setPersistentDomain(["voiceEnabled": true, "startTaskLabel": "example"], forName: domain)

        let backup = try #require(try reset.run())

        let data = try Data(contentsOf: backup)
        let saved = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(saved["voiceEnabled"] as? Bool == true)
        #expect(saved["startTaskLabel"] as? String == "example")
        #expect(UserDefaults.standard.persistentDomain(forName: domain)?.isEmpty ?? true)
    }

    @Test func writesNoCopyWhenThereAreNoSettings() throws {
        defer { cleanUp() }

        #expect(try reset.run() == nil)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test func keepsTheSettingsWhenTheCopyCannotBeSaved() throws {
        defer { cleanUp() }
        try Data().write(to: directory)
        UserDefaults.standard.setPersistentDomain(["voiceEnabled": true], forName: domain)

        #expect(throws: (any Error).self) { try reset.run() }
        #expect(UserDefaults.standard.persistentDomain(forName: domain)?["voiceEnabled"] as? Bool == true)
    }

    @Test func isRequestedByTheOptionKeyOrTheLaunchArgument() {
        #expect(SettingsReset.isRequested(arguments: ["Beth"], isOptionHeld: true))
        #expect(SettingsReset.isRequested(arguments: ["Beth", "--reset-settings"], isOptionHeld: false))
        #expect(!SettingsReset.isRequested(arguments: ["Beth"], isOptionHeld: false))
    }
}
