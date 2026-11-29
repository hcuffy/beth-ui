import Foundation

extension GitRepositoryQueries {
    public static let fallbackDefaultBranches = ["main", "master"]

    public func originUrl(path: String) async -> String? {
        await output(["remote", "get-url", "origin"], path: path).flatMap(Self.trimmed)
    }

    public func originRemote(path: String) async -> RemoteRepository? {
        await originUrl(path: path).flatMap(RemoteUrlParser.parse)
    }

    public func defaultRemoteBranch(path: String) async -> String? {
        if let reference = await output(["symbolic-ref", "--short", "refs/remotes/origin/HEAD"], path: path).flatMap(Self.trimmed),
            let name = GitPushPolicy.branchName(fromRemoteReference: reference), GitRefValidator.isValidBranchName(name)
        {
            return name
        }
        for candidate in Self.fallbackDefaultBranches {
            if await output(["rev-parse", "--verify", "--quiet", "refs/remotes/origin/\(candidate)"], path: path).flatMap(Self.trimmed) != nil {
                return candidate
            }
        }
        return nil
    }

    private static func trimmed(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
