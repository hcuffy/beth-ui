import Foundation

public enum HooksInstallerError: Error, Sendable, Equatable {
    case changedSinceReview
    case writeFailed(String)
    case unreadable(String)
    case refused(String)

    public var message: String {
        switch self {
        case .changedSinceReview: "settings.json changed after the preview. Review the change again."
        case .writeFailed(let reason): "Could not write settings.json: \(reason)"
        case .unreadable(let reason): reason
        case .refused(let reason): reason
        }
    }
}

public struct HooksPreview: Sendable, Equatable, Identifiable {
    public let config: ConfigDirectory
    public let plan: HookPlan
    public let backupPath: String?
    public let targetPath: String
    public let symlinkPath: String?

    public var targetDescription: String {
        guard symlinkPath != nil else { return targetPath }
        return "settings.json → \(targetPath)"
    }

    public var id: String { config.id + (plan.action == .install ? ":install" : ":remove") }
}

public struct HooksInstaller: Sendable {
    private let planner: HooksSettingsPlanner
    private let now: @Sendable () -> Date
    private let homeDirectory: String

    public init(command: String, homeDirectory: String = NSHomeDirectory(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.planner = HooksSettingsPlanner(command: command)
        self.homeDirectory = homeDirectory
        self.now = now
    }

    private struct ResolvedTarget {
        var path: String
        var symlinkPath: String?
    }

    private func resolveTarget(of config: ConfigDirectory) throws(HooksInstallerError) -> ResolvedTarget {
        guard !config.isReadOnly else {
            throw .refused("\(config.path) was found only in a running process. Beth does not change settings there.")
        }
        let path = config.settingsPath
        let home = Self.realPath(homeDirectory) ?? URL(fileURLWithPath: homeDirectory).standardized.path
        var info = stat()
        let exists = lstat(path, &info) == 0
        let isLink = exists && (info.st_mode & S_IFMT) == S_IFLNK
        let real: String
        if exists {
            guard let resolved = Self.realPath(path) else {
                throw .refused("settings.json is a symbolic link to a file that does not exist. Beth does not write there.")
            }
            real = resolved
        } else {
            guard let folder = Self.realPath(config.path) else { throw .refused("The folder \(config.path) does not exist.") }
            real = folder + "/settings.json"
        }
        guard real.hasPrefix(home.hasSuffix("/") ? home : home + "/") else {
            throw .refused("settings.json resolves to \(real), which is outside your home folder. Beth does not write there.")
        }
        if exists {
            var target = stat()
            guard lstat(real, &target) == 0, (target.st_mode & S_IFMT) == S_IFREG else {
                throw .refused("settings.json resolves to \(real), which is not a regular file. Beth does not write there.")
            }
        }
        return ResolvedTarget(path: real, symlinkPath: isLink || real != path ? path : nil)
    }

    private static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    public func state(of config: ConfigDirectory) -> HookInstallState {
        planner.state(of: FileManager.default.contents(atPath: config.settingsPath))
    }

    public func preview(_ action: HookAction, for config: ConfigDirectory) throws(HooksInstallerError) -> HooksPreview {
        let target = try resolveTarget(of: config)
        let data = FileManager.default.contents(atPath: target.path)
        let plan: HookPlan
        do {
            plan = try planner.plan(action, for: data)
        } catch {
            throw .unreadable(error.reason)
        }
        let backup = data == nil ? nil : backupPath(for: target.path)
        return HooksPreview(config: config, plan: plan, backupPath: backup, targetPath: target.path, symlinkPath: target.symlinkPath)
    }

    public func apply(_ preview: HooksPreview) throws(HooksInstallerError) {
        let path = preview.targetPath
        guard try resolveTarget(of: preview.config).path == path else { throw .changedSinceReview }
        let manager = FileManager.default
        guard manager.contents(atPath: path) == preview.plan.original else { throw .changedSinceReview }
        do {
            var permissions: NSNumber?
            if let backup = preview.backupPath {
                permissions = (try? manager.attributesOfItem(atPath: path))?[.posixPermissions] as? NSNumber
                try manager.copyItem(atPath: path, toPath: backup)
            }
            try Data(preview.plan.after.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
            if let permissions {
                try manager.setAttributes([.posixPermissions: permissions], ofItemAtPath: path)
            }
        } catch {
            throw .writeFailed(error.localizedDescription)
        }
    }

    private func backupPath(for settingsPath: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let base = settingsPath + ".beth-backup-" + formatter.string(from: now())
        var candidate = base
        var counter = 1
        while FileManager.default.fileExists(atPath: candidate) {
            candidate = base + "-\(counter)"
            counter += 1
        }
        return candidate
    }
}
