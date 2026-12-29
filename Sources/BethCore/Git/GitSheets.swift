import Foundation

public struct PushPreview: Sendable, Equatable {
    public let path: String
    public let action: GitAction
    public let aheadCount: Int
    public let commits: [CommitSummary]
    public let target: GitPushTarget

    public var destination: String { "\(target.remote)/\(target.destination)" }
}

public struct GitResetRequest: Sendable, Equatable {
    public let path: String
    public let isHard: Bool
}

public struct GitAbortRequest: Sendable, Equatable {
    public let path: String
    public let operation: RepositoryOperation

    public var title: String { "Abort \(operation.commandName)?" }
    public var warning: String {
        "Your manual edits and resolved files from this \(operation.commandName) will be lost. This cannot be undone."
    }
}

public enum GitSheet: Identifiable, Equatable {
    case abort(GitAbortRequest)
    case push(PushPreview)
    case reset(GitResetRequest)
    case stash(path: String)

    public var id: String {
        switch self {
        case .abort(let request): "abort:" + request.path
        case .push(let preview): "push:" + preview.path
        case .reset(let request): "reset:" + request.path + (request.isHard ? ":hard" : ":soft")
        case .stash(let path): "stash:" + path
        }
    }
}

public struct GitActionReport: Sendable, Equatable {
    public let path: String
    public let title: String
    public let outcome: GitActionOutcome
}

public struct GitRepositoryDetails: Sendable, Equatable {
    public let path: String
    public let operation: RepositoryOperation?
    public let unmerged: [UnmergedFile]
    public let stashes: [StashEntry]
}
