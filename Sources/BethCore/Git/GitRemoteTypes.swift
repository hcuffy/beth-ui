import Foundation

public struct GitRemoteOverride: Sendable, Equatable, Codable {
    public var remote: String?
    public var defaultBranch: String?

    public init(remote: String? = nil, defaultBranch: String? = nil) {
        self.remote = remote
        self.defaultBranch = defaultBranch
    }

    public var isEmpty: Bool {
        (remote ?? "").isEmpty && (defaultBranch ?? "").isEmpty
    }
}

public struct GitRemoteBase: Sendable, Equatable {
    public let remote: String
    public let branch: String

    public init(remote: String, branch: String) {
        self.remote = remote
        self.branch = branch
    }
}

public enum GitRemoteError: Error, Sendable, Equatable {
    case noRemote
    case ambiguousRemote([String])
    case defaultBranchUnknown(remote: String)

    public var message: String {
        switch self {
        case .noRemote:
            "This repository has no remote. Add one with git remote add."
        case .ambiguousRemote(let names):
            "This repository has several remotes (\(names.joined(separator: ", "))) and none is set as the upstream of the current branch. Set an upstream for the branch first."
        case .defaultBranchUnknown(let remote):
            "The default branch of \(remote) could not be found."
        }
    }
}

public enum GitRemoteName {
    private static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._/-")

    public static func isValid(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 100, !name.hasPrefix("-"), !name.hasPrefix("."), !name.hasPrefix("/"), !name.hasSuffix("/"),
            !name.hasSuffix(".lock"), !name.contains(".."), !name.contains("//")
        else { return false }
        return name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}
