import Foundation

public enum GitConfirmation: Sendable, Equatable {
    case push(GitPushTarget)
    case reset(GitResetSnapshot)

    public var pushTarget: GitPushTarget? {
        if case .push(let target) = self { return target }
        return nil
    }

    public var resetSnapshot: GitResetSnapshot? {
        if case .reset(let snapshot) = self { return snapshot }
        return nil
    }
}

public enum GitPushTargetError: Error, Sendable, Equatable {
    case noCurrentBranch
    case invalidBranch(String)
    case missingUpstream
    case targetChanged
    case remote(GitRemoteError)

    public var message: String {
        switch self {
        case .noCurrentBranch: "No branch is checked out, so there is nothing to push."
        case .invalidBranch(let name): "\"\(name)\" is not a valid branch name."
        case .missingUpstream: "This branch has no upstream branch on a remote. Use Push to origin instead."
        case .targetChanged: "The branch or its push target changed, so nothing was pushed. Check it and push again."
        case .remote(let error): error.message
        }
    }
}
