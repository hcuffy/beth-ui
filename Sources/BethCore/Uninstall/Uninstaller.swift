import Foundation

public struct Uninstaller: Sendable {
    private let environment: UninstallEnvironment
    private let system: any UninstallSystem

    public init(environment: UninstallEnvironment, system: any UninstallSystem) {
        self.environment = environment
        self.system = system
    }

    public func run(_ items: [UninstallItem], selection: Set<UninstallItemKind>) async -> UninstallReport {
        var report = UninstallReport()
        let chosen = items.filter { selection.contains($0.kind) }.sorted { $0.kind < $1.kind }
        for item in chosen {
            let failures = await remove(item, report: &report)
            if failures.isEmpty {
                report.removed.append(item.kind)
            } else {
                report.failures += failures.map { UninstallFailure(title: item.title, message: $0) }
                if item.kind == .claudeHooks {
                    report.isStopped = true
                    return report
                }
            }
        }
        moveApplicationToTrash(report: &report)
        return report
    }

    private func remove(_ item: UninstallItem, report: inout UninstallReport) async -> [String] {
        do {
            switch item.kind {
            case .claudeHooks:
                return removeClaudeHooks()
            case .loginItem:
                try system.unregisterLoginItem()
            case .signingCertificate:
                try system.removeSigningCertificate()
            case .privacyPermissions:
                try await system.resetPrivacyPermissions(bundleIdentifier: environment.bundleIdentifier)
            case .preferences:
                system.removePreferences(bundleIdentifier: environment.bundleIdentifier)
                return removeFiles(item.paths, report: &report)
            case .commandLink:
                return removeCommandLink()
            case .applicationSupport, .caches, .httpStorages, .savedApplicationState:
                return removeFiles(item.paths, report: &report)
            }
        } catch {
            return [error.message]
        }
        return []
    }

    private func removeClaudeHooks() -> [String] {
        let inventory = UninstallInventory(environment: environment, system: system)
        let installer = inventory.hooksInstaller
        var failures = inventory.unreadableConfigs().map { "\($0.settingsPath): Beth cannot read this file. Fix it or uncheck this item." }
        for config in inventory.configsWithBethHooks() {
            do {
                try installer.apply(try installer.preview(.remove, for: config))
            } catch {
                failures.append("\(config.settingsPath): \(error.message)")
            }
        }
        return failures
    }

    private func removeCommandLink() -> [String] {
        guard UninstallInventory(environment: environment, system: system).commandLinkIsBeths() else { return [] }
        do {
            try FileManager.default.removeItem(atPath: environment.commandLinkPath)
        } catch {
            return [error.localizedDescription]
        }
        return []
    }

    private func removeFiles(_ paths: [String], report: inout UninstallReport) -> [String] {
        let remover = UninstallFileRemover(homeDirectory: environment.homeDirectory)
        var failures: [String] = []
        for path in paths {
            let outcome = remover.remove(path)
            report.kept += outcome.kept
            failures += outcome.failures
        }
        return failures
    }

    private func moveApplicationToTrash(report: inout UninstallReport) {
        guard let path = environment.applicationPath, path.hasSuffix(".app") else { return }
        do {
            try system.moveToTrash(path: path)
            report.movedApplicationToTrash = true
        } catch {
            report.failures.append(UninstallFailure(title: "Move Beth to the Trash", message: error.message))
        }
    }
}
