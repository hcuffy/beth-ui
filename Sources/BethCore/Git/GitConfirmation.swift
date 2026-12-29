import Foundation

public enum GitConfirmation: Sendable, Equatable {
    case push(GitPushTarget)
    case reset(GitResetSnapshot)
    case abort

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
    case unknownPushUrl(remote: String)
    case remote(GitRemoteError)

    public var message: String {
        switch self {
        case .noCurrentBranch: "No branch is checked out, so there is nothing to push."
        case .invalidBranch(let name): "\"\(name)\" is not a valid branch name."
        case .missingUpstream: "This branch has no upstream branch on a remote. Use Push to origin instead."
        case .unknownPushUrl(let remote): "Beth could not read where \(remote) pushes to, so nothing was pushed."
        case .targetChanged: "The branch or its push target changed, so nothing was pushed. Check it and push again."
        case .remote(let error): error.message
        }
    }
}
