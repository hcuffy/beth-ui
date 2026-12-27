import Foundation

public enum RepositoryOperation: Sendable, Equatable {
    case merge
    case rebase
    case cherryPick
    case revert

    public var title: String {
        switch self {
        case .merge: "Merge"
        case .rebase: "Rebase"
        case .cherryPick: "Cherry-pick"
        case .revert: "Revert"
        }
    }

    public var commandName: String {
        switch self {
        case .merge: "merge"
        case .rebase: "rebase"
        case .cherryPick: "cherry-pick"
        case .revert: "revert"
        }
    }
}

public struct StashRequest: Sendable, Equatable {
    public var message: String
    public var includesUntracked: Bool

    public init(message: String = "", includesUntracked: Bool = false) {
        self.message = message
        self.includesUntracked = includesUntracked
    }
}

public struct WorktreeRequest: Sendable, Equatable {
    public var branch: String
    public var path: String
    public var defaultBranch: String
    public var remote: String

    public init(branch: String, path: String, defaultBranch: String, remote: String = GitRepositoryQueries.fallbackRemoteName) {
        self.branch = branch
        self.path = path
        self.defaultBranch = defaultBranch
        self.remote = remote
    }
}

public enum GitAction: Sendable, Equatable {
    case pull
    case pullRebase
    case push
    case pushToOrigin(branch: String)
    case stash(StashRequest)
    case stashApply(index: Int)
    case stashPop(index: Int)
    case stashDrop(index: Int)
    case resetSoft(target: String)
    case resetHard(target: String)
    case continueOperation(RepositoryOperation)
    case abortOperation(RepositoryOperation)
    case fetchRemote(String)
    case switchToNewBranch(branch: String, defaultBranch: String, remote: String = GitRepositoryQueries.fallbackRemoteName)
    case addWorktree(WorktreeRequest)

    public static var fetchOrigin: GitAction { .fetchRemote(GitRepositoryQueries.fallbackRemoteName) }

    public var usesNetwork: Bool {
        switch self {
        case .pull, .pullRebase, .push, .pushToOrigin, .fetchRemote: true
        default: false
        }
    }

    public func title(for target: GitPushTarget?) -> String {
        guard case .pushToOrigin = self, let target else { return title }
        return "Push to \(target.remote)"
    }

    public var title: String {
        switch self {
        case .pull: "Pull"
        case .pullRebase: "Pull (rebase)"
        case .push: "Push"
        case .pushToOrigin: "Push"
        case .stash: "Stash"
        case .stashApply: "Apply stash"
        case .stashPop: "Pop stash"
        case .stashDrop: "Drop stash"
        case .resetSoft: "Reset (soft)"
        case .resetHard: "Reset (hard)"
        case .continueOperation(let operation): "Continue \(operation.commandName)"
        case .abortOperation(let operation): "Abort \(operation.commandName)"
        case .fetchRemote: "Fetch"
        case .switchToNewBranch: "Create branch"
        case .addWorktree: "Add worktree"
        }
    }
}

public enum GitActionError: Error, Equatable {
    case invalidBranch(String)
    case invalidTarget(String)
    case invalidRemote(String)
    case invalidStashIndex(Int)
    case missingUpstream
}

public struct GitActionFailure: Sendable, Equatable {
    public let message: String
    public let needsCredentials: Bool
}

public enum GitActionOutcome: Sendable, Equatable {
    case succeeded(String)
    case failed(GitActionFailure)
    case refused(String)
}

public struct CommitSummary: Sendable, Equatable, Identifiable {
    public let hash: String
    public let shortHash: String
    public let subject: String

    public var id: String { hash }
    public var display: String { "\(shortHash) \(subject)" }

    public init(hash: String, shortHash: String, subject: String) {
        self.hash = hash
        self.shortHash = shortHash
        self.subject = subject
    }
}

public struct StashEntry: Sendable, Equatable, Identifiable {
    public let index: Int
    public let message: String

    public var id: Int { index }
}

public struct ResetImpact: Sendable, Equatable {
    public let uncommittedFiles: [String]
    public let leavingCommits: [CommitSummary]
}

public enum UnmergedKind: Sendable, Equatable {
    case bothModified
    case bothAdded
    case deletedByUs
    case deletedByThem
}

public struct UnmergedStage: Sendable, Hashable {
    public static let symbolicLinkMode = "120000"
    public static let submoduleMode = "160000"

    public let mode: String
    public let object: String

    public init(mode: String, object: String) {
        self.mode = mode
        self.object = object
    }
}

public struct UnmergedFile: Sendable, Hashable, Identifiable {
    public let path: String
    public let kind: UnmergedKind
    public var stages: [Int: UnmergedStage] = [:]

    public var id: String { path }

    public func hasStage(mode: String) -> Bool {
        stages.values.contains { $0.mode == mode }
    }
}
