import Foundation
import Testing

@testable import BethCore

struct UninstallerFullRunTests {
    @Test func inventoryListsEverythingBethWrote() throws {
        let home = UninstallHome()
        try home.populate()
        let items = UninstallInventory(environment: home.environment, system: FakeUninstallSystem()).items()
        #expect(items.map(\.kind) == UninstallItemKind.allCases)
        let hooks = try #require(items.first { $0.kind == .claudeHooks })
        #expect(hooks.paths == [home.claudeSettingsPath])
        #expect(items.first { $0.kind == .commandLink }?.paths == [home.environment.commandLinkPath])
    }

    @Test func inventoryLeavesOutWhatIsNotThere() {
        let home = UninstallHome()
        let system = FakeUninstallSystem(loginItemEnabled: false, certificatePresent: false)
        let items = UninstallInventory(environment: home.environment, system: system).items()
        #expect(items.map(\.kind) == [.privacyPermissions, .preferences])
    }

    @Test func inventoryIgnoresForeignCommandLink() throws {
        let home = UninstallHome()
        try FileManager.default.createDirectory(atPath: home.home + "/.local/bin", withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: home.environment.commandLinkPath, withDestinationPath: "/usr/local/bin/other")
        let inventory = UninstallInventory(environment: home.environment, system: FakeUninstallSystem())
        #expect(!inventory.items().map(\.kind).contains(.commandLink))
    }

    @Test func runRemovesCheckedItemsAndKeepsTheRest() async throws {
        let home = UninstallHome()
        try home.populate()
        let system = FakeUninstallSystem()
        let items = UninstallInventory(environment: home.environment, system: system).items()
        let selection = Set(UninstallItemKind.allCases).subtracting([.caches])
        let report = await Uninstaller(environment: home.environment, system: system).run(items, selection: selection)

        #expect(report.failures.isEmpty)
        #expect(report.movedApplicationToTrash)
        #expect(Set(report.removed) == selection)
        #expect(!home.exists(home.environment.supportPaths.directory))
        #expect(!home.exists(home.environment.httpStoragesPath))
        #expect(!home.exists(home.environment.savedApplicationStatePath))
        #expect(!home.exists(home.environment.preferencesPath))
        #expect(!home.exists(home.environment.commandLinkPath))
        #expect(home.exists(home.environment.cachesPath + "/Cache.db"))
        #expect(
            system.recordedCalls == [
                "unregisterLoginItem", "removeSigningCertificate", "resetPrivacyPermissions:" + UninstallHome.bundleIdentifier,
                "removePreferences:" + UninstallHome.bundleIdentifier, "moveToTrash:" + home.home + "/Applications/Beth.app",
            ])
    }

    @Test func runRevertsOnlyBethsHooks() async throws {
        let home = UninstallHome()
        try home.populate()
        let system = FakeUninstallSystem()
        let items = UninstallInventory(environment: home.environment, system: system).items()
        _ = await Uninstaller(environment: home.environment, system: system).run(items, selection: [.claudeHooks])
        let settings = try home.settingsObject()
        #expect(settings["model"] as? String == "opus")
        let hooks = try #require(settings["hooks"] as? [String: Any])
        #expect(Array(hooks.keys) == ["Stop"])
        let stop = try #require(hooks["Stop"] as? [[String: Any]])
        let commands = stop.flatMap { ($0["hooks"] as? [[String: Any]]) ?? [] }.compactMap { $0["command"] as? String }
        #expect(commands == ["/usr/local/bin/notify"])
    }

    @Test func runNeverTouchesShellProfileOrBackups() async throws {
        let home = UninstallHome()
        try home.populate()
        let profile = FileManager.default.contents(atPath: home.home + "/.zprofile")
        let backupsBefore = try backups(in: home)
        let system = FakeUninstallSystem()
        let items = UninstallInventory(environment: home.environment, system: system).items()
        _ = await Uninstaller(environment: home.environment, system: system).run(items, selection: Set(UninstallItemKind.allCases))
        #expect(FileManager.default.contents(atPath: home.home + "/.zprofile") == profile)
        #expect(home.exists(home.home + "/.zprofile.beth-backup-20260101-000000"))
        let backupsAfter = try backups(in: home)
        #expect(backupsBefore.isSubset(of: backupsAfter))
        #expect(backupsAfter.count == backupsBefore.count + 1)
    }

    @Test func uncheckedSigningCertificateIsLeftAlone() async throws {
        let home = UninstallHome()
        let system = FakeUninstallSystem()
        let items = UninstallInventory(environment: home.environment, system: system).items()
        _ = await Uninstaller(environment: home.environment, system: system).run(items, selection: [.loginItem])
        #expect(!system.recordedCalls.contains("removeSigningCertificate"))
    }

    @Test func failuresAreReportedAndTheRestContinues() async throws {
        let home = UninstallHome()
        try home.populate()
        let system = FakeUninstallSystem(failingCall: "removeSigningCertificate")
        let items = UninstallInventory(environment: home.environment, system: system).items()
        let report = await Uninstaller(environment: home.environment, system: system).run(items, selection: Set(UninstallItemKind.allCases))
        #expect(report.failures.map(\.message) == ["removeSigningCertificate failed"])
        #expect(!report.removed.contains(.signingCertificate))
        #expect(!home.exists(home.environment.supportPaths.directory))
        #expect(report.movedApplicationToTrash)
    }

    @Test func aFailedHookRemovalStopsTheUninstall() async throws {
        let home = UninstallHome()
        try home.populate()
        let system = FakeUninstallSystem()
        let items = UninstallInventory(environment: home.environment, system: system).items()
        home.write("not json", to: home.claudeSettingsPath)
        let report = await Uninstaller(environment: home.environment, system: system).run(items, selection: Set(UninstallItemKind.allCases))
        #expect(report.isStopped && !report.movedApplicationToTrash && report.removed.isEmpty)
        #expect(report.failures.map(\.title) == ["Beth's hooks in Claude Code settings"])
        #expect(home.exists(home.environment.supportPaths.hookScript))
        #expect(system.recordedCalls.isEmpty)
    }

    @Test func unreadableSettingsAreListedNotSkipped() throws {
        let home = UninstallHome()
        home.write("not json", to: home.claudeSettingsPath)
        let inventory = UninstallInventory(environment: home.environment, system: FakeUninstallSystem())
        #expect(inventory.unreadableConfigs().map(\.settingsPath) == [home.claudeSettingsPath])
        let item = try #require(inventory.items().first { $0.kind == .claudeHooks })
        #expect(item.paths == [home.claudeSettingsPath] && item.detail.contains("cannot read"))
    }

    private func backups(in home: UninstallHome) throws -> Set<String> {
        let claude = try FileManager.default.contentsOfDirectory(atPath: home.home + "/.claude").filter { $0.contains(".beth-backup-") }
        let root = try FileManager.default.contentsOfDirectory(atPath: home.home).filter { $0.contains(".beth-backup-") }
        return Set(claude.map { ".claude/" + $0 } + root)
    }
}
