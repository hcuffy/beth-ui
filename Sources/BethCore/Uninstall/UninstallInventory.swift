import Foundation

public struct UninstallInventory: Sendable {
    public static let signingCertificateName = "Beth Dev"

    private let environment: UninstallEnvironment
    private let system: any UninstallSystem

    public init(environment: UninstallEnvironment, system: any UninstallSystem) {
        self.environment = environment
        self.system = system
    }

    public var hooksInstaller: HooksInstaller {
        HooksInstaller(command: environment.supportPaths.hookCommand, homeDirectory: environment.homeDirectory)
    }

    public func configsWithBethHooks() -> [ConfigDirectory] {
        let installer = hooksInstaller
        return SessionDiscovery(homeDirectory: environment.homeDirectory).configDirectories().filter { config in
            switch installer.state(of: config) {
            case .installed, .partial: true
            case .notInstalled, .unreadable: false
            }
        }
    }

    public func unreadableConfigs() -> [ConfigDirectory] {
        let installer = hooksInstaller
        return SessionDiscovery(homeDirectory: environment.homeDirectory).configDirectories().filter { config in
            if case .unreadable = installer.state(of: config) { return true }
            let path = config.settingsPath
            return FileManager.default.fileExists(atPath: path) && FileManager.default.contents(atPath: path) == nil
        }
    }

    public func commandLinkIsBeths() -> Bool {
        let path = environment.commandLinkPath
        guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else { return false }
        return HelperInstaller.isInsideBethApp(destination)
    }

    public func items() -> [UninstallItem] {
        var items: [UninstallItem] = []
        let configs = configsWithBethHooks()
        let unreadable = unreadableConfigs()
        if !configs.isEmpty || !unreadable.isEmpty {
            items.append(hooksItem(configs: configs, unreadable: unreadable))
        }
        if system.isLoginItemEnabled() {
            items.append(UninstallItem(kind: .loginItem, title: "Launch at login", detail: "Beth no longer starts when you log in."))
        }
        if commandLinkIsBeths() {
            items.append(
                UninstallItem(
                    kind: .commandLink, title: "The beth command link", detail: "The symbolic link to the beth command.",
                    paths: [environment.commandLinkPath]))
        }
        if system.hasSigningCertificate() {
            items.append(
                UninstallItem(
                    kind: .signingCertificate, title: "\"\(Self.signingCertificateName)\" signing certificate",
                    detail: "The local code signing certificate and its private key in the login keychain. Other Keychain items stay."))
        }
        items.append(
            UninstallItem(
                kind: .privacyPermissions, title: "Privacy permissions",
                detail: "Resets Beth's calendar, microphone and speech recognition permissions in System Settings."))
        items += fileItems()
        return items
    }

    private func hooksItem(configs: [ConfigDirectory], unreadable: [ConfigDirectory]) -> UninstallItem {
        var detail = "Only Beth's hook entries are removed. Other settings and hooks stay. A .beth-backup- copy is saved next to each file."
        if !unreadable.isEmpty {
            detail += " Beth cannot read: \(unreadable.map(\.settingsPath).joined(separator: ", ")). Fix it, or uncheck this item."
        }
        return UninstallItem(
            kind: .claudeHooks, title: "Beth's hooks in Claude Code settings", detail: detail,
            paths: (configs + unreadable).map(\.settingsPath))
    }

    private func fileItems() -> [UninstallItem] {
        let candidates = [
            UninstallItem(
                kind: .applicationSupport, title: "Beth's data folder",
                detail:
                    "Hook script, hook events, custom server list, Inbox marks, local tasks, widgets, insights, the remote connector call log, settings copies and conflict backups.",
                paths: [environment.supportPaths.directory]),
            UninstallItem(kind: .caches, title: "Caches", detail: "Cached files macOS keeps for Beth.", paths: [environment.cachesPath]),
            UninstallItem(
                kind: .httpStorages, title: "Web storage", detail: "Cookies and web data macOS keeps for Beth.",
                paths: [environment.httpStoragesPath]),
            UninstallItem(
                kind: .savedApplicationState, title: "Saved window state", detail: "Window positions macOS restores at launch.",
                paths: [environment.savedApplicationStatePath]),
        ]
        var items = candidates.filter { $0.paths.contains(where: UninstallFileRemover.exists) }
        items.append(
            UninstallItem(
                kind: .preferences, title: "Settings",
                detail: "All of Beth's settings: switches, hotkey, folders, approved repositories, terminal tabs.",
                paths: [environment.preferencesPath]))
        return items
    }
}
