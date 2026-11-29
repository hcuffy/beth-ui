import Foundation

public struct HelperInstallPlan: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case create
        case replaceSymlink(currentTarget: String)
        case alreadyInstalled
        case refuse(reason: String)
    }

    public let linkPath: String
    public let target: String
    public let createsDirectory: Bool
    public let action: Action

    public var canApply: Bool {
        switch action {
        case .create, .replaceSymlink: true
        case .alreadyInstalled, .refuse: false
        }
    }

    public var summary: [String] {
        var lines: [String] = []
        switch action {
        case .create:
            lines.append("Create the symbolic link \(linkPath) pointing to \(target).")
        case .replaceSymlink(let currentTarget):
            lines.append("Replace the symbolic link \(linkPath) (now pointing to \(currentTarget)) with one pointing to \(target).")
        case .alreadyInstalled:
            lines.append("\(linkPath) already points to \(target). Nothing to do.")
        case .refuse(let reason):
            lines.append("Nothing will be changed: \(reason)")
        }
        if createsDirectory, canApply {
            lines.append("The folder \((linkPath as NSString).deletingLastPathComponent) does not exist yet and will be created.")
        }
        if canApply { lines.append("No shell profile and no system folder is edited.") }
        return lines
    }
}

public enum HelperInstallError: Error, Equatable, Sendable {
    case notApplicable
    case failed(String)

    public var message: String {
        switch self {
        case .notApplicable: "The plan cannot be applied."
        case .failed(let text): text
        }
    }
}

public enum HelperInstaller {
    public static let commandName = "beth"
    public static let bundledRelativePath = "Contents/Helpers/beth"

    public static func defaultLinkPath(home: String = NSHomeDirectory()) -> String {
        home + "/.local/bin/" + commandName
    }

    public static func bundledBinary(bundlePath: String, fileManager: FileManager = .default) -> String? {
        let path = (bundlePath as NSString).appendingPathComponent(bundledRelativePath)
        return fileManager.isExecutableFile(atPath: path) ? path : nil
    }

    public static func bundledDirectory(bundlePath: String, fileManager: FileManager = .default) -> String? {
        bundledBinary(bundlePath: bundlePath, fileManager: fileManager).map { ($0 as NSString).deletingLastPathComponent }
    }

    public static func isInsideBethApp(_ path: String) -> Bool {
        path.contains("/Beth.app/")
    }

    public static func plan(binary: String, linkPath: String, fileManager: FileManager = .default) -> HelperInstallPlan {
        let directory = (linkPath as NSString).deletingLastPathComponent
        let missingDirectory = !fileManager.fileExists(atPath: directory)
        func result(_ action: HelperInstallPlan.Action) -> HelperInstallPlan {
            HelperInstallPlan(linkPath: linkPath, target: binary, createsDirectory: missingDirectory, action: action)
        }
        guard let attributes = try? fileManager.attributesOfItem(atPath: linkPath) else { return result(.create) }
        guard attributes[.type] as? FileAttributeType == .typeSymbolicLink else {
            return result(.refuse(reason: "\(linkPath) exists and is not a symbolic link."))
        }
        guard let current = try? fileManager.destinationOfSymbolicLink(atPath: linkPath) else {
            return result(.refuse(reason: "\(linkPath) cannot be read."))
        }
        if current == binary { return result(.alreadyInstalled) }
        guard isInsideBethApp(current) else {
            return result(.refuse(reason: "\(linkPath) is a symbolic link to \(current), which is not inside a Beth app."))
        }
        return result(.replaceSymlink(currentTarget: current))
    }

    public static func apply(_ plan: HelperInstallPlan, fileManager: FileManager = .default) throws(HelperInstallError) {
        guard plan.canApply else { throw .notApplicable }
        let directory = (plan.linkPath as NSString).deletingLastPathComponent
        do {
            if plan.createsDirectory {
                try fileManager.createDirectory(atPath: directory, withIntermediateDirectories: true)
            }
            if case .replaceSymlink = plan.action { try fileManager.removeItem(atPath: plan.linkPath) }
            try fileManager.createSymbolicLink(atPath: plan.linkPath, withDestinationPath: plan.target)
        } catch {
            throw .failed(error.localizedDescription)
        }
    }

    public static func isOnPath(directory: String, searchDirectories: [String]) -> Bool {
        let wanted = (directory as NSString).standardizingPath
        return searchDirectories.contains { ($0 as NSString).standardizingPath == wanted }
    }
}
