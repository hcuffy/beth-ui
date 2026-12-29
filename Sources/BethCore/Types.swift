import Foundation

public struct AheadBehind: Sendable, Equatable {
    public let ahead: Int
    public let behind: Int

    public init(ahead: Int, behind: Int) {
        self.ahead = ahead
        self.behind = behind
    }
}

public struct GitBranch: Sendable, Equatable, Identifiable {
    public let name: String
    public let lastCommitDate: Date?
    public let isCurrent: Bool

    public var id: String { name }

    public init(name: String, lastCommitDate: Date?, isCurrent: Bool) {
        self.name = name
        self.lastCommitDate = lastCommitDate
        self.isCurrent = isCurrent
    }
}

public struct GitWorktree: Sendable, Equatable, Identifiable {
    public let path: String
    public let branch: String?

    public var id: String { path }

    public init(path: String, branch: String?) {
        self.path = path
        self.branch = branch
    }
}

public struct GitStatusSummary: Sendable, Equatable {
    public let branchName: String
    public let isDetached: Bool
    public let changedFileCount: Int
    public var aheadBehind: AheadBehind?

    public init(branchName: String, isDetached: Bool, changedFileCount: Int) {
        self.branchName = branchName
        self.isDetached = isDetached
        self.changedFileCount = changedFileCount
    }
}

public struct GitRepositoryListings: Sendable, Equatable {
    public let branches: [GitBranch]
    public let worktrees: [GitWorktree]

    public init(branches: [GitBranch], worktrees: [GitWorktree]) {
        self.branches = branches
        self.worktrees = worktrees
    }
}

public enum RepositoryTrust: Sendable, Equatable {
    case trusted
    case needsApproval
    case approved
}

public struct GitRepository: Sendable, Equatable, Identifiable {
    public let name: String
    public let path: String
    public let currentBranch: String
    public let isDetached: Bool
    public let changedFileCount: Int
    public let aheadBehind: AheadBehind?
    public let branches: [GitBranch]
    public let worktrees: [GitWorktree]
    public let errorMessage: String?
    public private(set) var trust: RepositoryTrust
    public private(set) var operation: RepositoryOperation?

    public var id: String { path }
    public var isDirty: Bool { changedFileCount > 0 }

    public init(path: String, status: GitStatusSummary, listings: GitRepositoryListings) {
        self.name = URL(fileURLWithPath: path).lastPathComponent
        self.path = path
        self.currentBranch = status.branchName
        self.isDetached = status.isDetached
        self.changedFileCount = status.changedFileCount
        self.aheadBehind = status.aheadBehind
        self.branches = listings.branches
        self.worktrees = listings.worktrees
        self.errorMessage = nil
        self.trust = .trusted
    }

    public init(path: String, branches: [GitBranch]) {
        self.name = URL(fileURLWithPath: path).lastPathComponent
        self.path = path
        self.currentBranch = branches.first { $0.isCurrent }?.name ?? "HEAD"
        self.isDetached = false
        self.changedFileCount = 0
        self.aheadBehind = nil
        self.branches = branches
        self.worktrees = []
        self.errorMessage = nil
        self.trust = .needsApproval
    }

    public init(path: String, errorMessage: String) {
        self.name = URL(fileURLWithPath: path).lastPathComponent
        self.path = path
        self.currentBranch = ""
        self.isDetached = false
        self.changedFileCount = 0
        self.aheadBehind = nil
        self.branches = []
        self.worktrees = []
        self.errorMessage = errorMessage
        self.trust = .trusted
    }

    public func withOperation(_ operation: RepositoryOperation?) -> GitRepository {
        var copy = self
        copy.operation = operation
        return copy
    }

    public func withTrust(_ trust: RepositoryTrust) -> GitRepository {
        var copy = self
        copy.trust = trust
        return copy
    }
}
