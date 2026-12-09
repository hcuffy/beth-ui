import Foundation

public struct GitPushPolicy: Sendable {
    public static let defaultProtectedBranches = ["main", "master", "trunk", "develop"]

    public let protectedBranches: [String]

    public init(protectedBranches: [String] = GitPushPolicy.defaultProtectedBranches) {
        self.protectedBranches = protectedBranches
    }

    public static func message(for branch: String) -> String {
        "Pushing to \(branch) is blocked in Beth. Open a pull request instead."
    }

    public func blockedBranch(candidates: [String], remoteDefault: String?) -> String? {
        let blocked = Set(protectedBranches + [remoteDefault].compactMap { $0 })
        return candidates.first { blocked.contains($0) }
    }

    public static func branchName(fromRemoteReference reference: String, remote: String) -> String? {
        var trimmed = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("remotes/") { trimmed = String(trimmed.dropFirst("remotes/".count)) }
        let prefix = remote + "/"
        guard trimmed.hasPrefix(prefix) else { return nil }
        let name = String(trimmed.dropFirst(prefix.count))
        return name.isEmpty ? nil : name
    }
}

extension GitAction {
    public var pushedBranch: String? {
        if case .pushToOrigin(let branch) = self { return branch }
        return nil
    }

    public var isPush: Bool {
        switch self {
        case .push, .pushToOrigin: true
        default: false
        }
    }
}
