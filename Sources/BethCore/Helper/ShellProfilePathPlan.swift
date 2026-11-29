import Foundation

public struct ShellProfilePathPlan: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case append
        case alreadyPresent
        case refuse(reason: String)
    }

    public let profilePath: String
    public let line: String
    public let action: Action

    public var canApply: Bool { action == .append }

    public var summary: [String] {
        switch action {
        case .append:
            [
                "Beth will add this exact line to the end of \(profilePath):",
                line,
                "The file is copied to a backup next to it first. Nothing else in it changes.",
            ]
        case .alreadyPresent: ["\(profilePath) already contains this line. Open a new terminal window to use `beth`."]
        case .refuse(let reason): ["Nothing will be changed: \(reason)"]
        }
    }
}

public struct ShellProfilePathRequest: Sendable {
    public var directory: String
    public var home: String

    public init(directory: String, home: String = NSHomeDirectory()) {
        self.directory = directory
        self.home = home
    }
}

public enum ShellProfilePath {
    public static let profileName = ".zprofile"
    public static let marker = "# Added by Beth: puts the beth command on PATH"

    public static func exportLine(for request: ShellProfilePathRequest) -> String {
        let directory = (request.directory as NSString).standardizingPath
        let home = (request.home as NSString).standardizingPath
        let shown = directory.hasPrefix(home + "/") ? "$HOME" + directory.dropFirst(home.count) : directory
        return "export PATH=\"\(shown):$PATH\""
    }

    public static func plan(_ request: ShellProfilePathRequest, fileManager: FileManager = .default) -> ShellProfilePathPlan {
        let line = exportLine(for: request)
        let profile = (request.home as NSString).appendingPathComponent(profileName)
        let resolved = URL(fileURLWithPath: profile).resolvingSymlinksInPath().path
        let home = URL(fileURLWithPath: request.home).resolvingSymlinksInPath().path
        func result(_ action: ShellProfilePathPlan.Action) -> ShellProfilePathPlan {
            ShellProfilePathPlan(profilePath: profile, line: line, action: action)
        }
        guard resolved.hasPrefix(home + "/") else {
            return result(.refuse(reason: "\(profile) points outside your home folder (\(resolved))."))
        }
        guard fileManager.fileExists(atPath: resolved) else { return result(.append) }
        guard let content = try? String(contentsOfFile: resolved, encoding: .utf8) else {
            return result(.refuse(reason: "\(profile) cannot be read as text."))
        }
        let present = content.split(whereSeparator: \.isNewline).contains { $0.trimmingCharacters(in: .whitespaces) == line }
        return result(present ? .alreadyPresent : .append)
    }

    public static func apply(_ plan: ShellProfilePathPlan, home: String = NSHomeDirectory(), fileManager: FileManager = .default)
        throws(HelperInstallError)
    {
        guard plan.canApply else { throw .notApplicable }
        let resolved = URL(fileURLWithPath: plan.profilePath).resolvingSymlinksInPath().path
        let root = URL(fileURLWithPath: home).resolvingSymlinksInPath().path
        guard resolved.hasPrefix(root + "/") else { throw .failed("\(plan.profilePath) points outside your home folder.") }
        do {
            var content = ""
            if fileManager.fileExists(atPath: resolved) {
                content = try String(contentsOfFile: resolved, encoding: .utf8)
                let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
                try fileManager.copyItem(atPath: resolved, toPath: resolved + ".beth-backup-" + stamp)
            }
            if !content.isEmpty, !content.hasSuffix("\n") { content += "\n" }
            content += "\n" + marker + "\n" + plan.line + "\n"
            try content.write(toFile: resolved, atomically: true, encoding: .utf8)
        } catch {
            throw .failed(error.localizedDescription)
        }
    }
}
