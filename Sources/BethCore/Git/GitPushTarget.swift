import Foundation

public struct GitPushTarget: Sendable, Equatable {
    public static let branchPrefix = "refs/heads/"

    public var remote: String
    public var source: String
    public var destination: String
    public var pushUrls: [String]

    public init(remote: String, source: String, destination: String, pushUrls: [String] = []) {
        self.remote = remote
        self.source = source
        self.destination = destination
        self.pushUrls = pushUrls
    }

    public var arguments: [String] {
        ["push", remote, Self.refspec(source: source, destination: destination)]
    }

    public static func refspec(source: String, destination: String) -> String {
        branchPrefix + source + ":" + branchPrefix + destination
    }

    public static func upstream(source: String, remote: String?, mergeReference: String?) -> GitPushTarget? {
        guard GitRefValidator.isValidBranchName(source), let remote, GitRefValidator.isValidBranchName(remote),
            let mergeReference, mergeReference.hasPrefix(branchPrefix)
        else { return nil }
        let destination = String(mergeReference.dropFirst(branchPrefix.count))
        guard GitRefValidator.isValidBranchName(destination) else { return nil }
        return GitPushTarget(remote: remote, source: source, destination: destination)
    }
}
