import Foundation

extension GitRepositoryQueries {
    public static let fallbackDefaultBranches = ["main", "master"]
    public static let fallbackRemoteName = "origin"

    public func originUrl(path: String) async -> String? {
        await remoteUrl(named: Self.fallbackRemoteName, path: path)
    }

    public func originRemote(path: String) async -> RemoteRepository? {
        await originUrl(path: path).flatMap(RemoteUrlParser.parse)
    }

    public func remoteUrl(named remote: String, path: String) async -> String? {
        guard GitRemoteName.isValid(remote) else { return nil }
        return await output(["remote", "get-url", remote], path: path).flatMap(Self.trimmed)
    }

    public func remoteRepository(path: String, override: GitRemoteOverride?) async -> RemoteRepository? {
        guard let remote = try? await resolveRemote(path: path, override: override) else { return nil }
        return await remoteUrl(named: remote, path: path).flatMap(RemoteUrlParser.parse)
    }

    public func remoteNames(path: String) async -> [String] {
        let names = await output(["remote"], path: path)?.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) }
        return (names ?? []).filter(GitRemoteName.isValid)
    }

    public func resolveRemote(path: String, override: GitRemoteOverride? = nil) async throws(GitRemoteError) -> String {
        let names = await remoteNames(path: path)
        guard !names.isEmpty else { throw .noRemote }
        if let preferred = override?.remote, names.contains(preferred) { return preferred }
        if names.count == 1, let only = names.first { return only }
        if let upstream = await upstreamRemote(path: path), names.contains(upstream) { return upstream }
        if names.contains(Self.fallbackRemoteName) { return Self.fallbackRemoteName }
        throw .ambiguousRemote(names)
    }

    public func resolveDefaultBranch(path: String, remote: String, override: GitRemoteOverride? = nil) async throws(GitRemoteError) -> String {
        guard GitRemoteName.isValid(remote) else { throw .defaultBranchUnknown(remote: remote) }
        if let preferred = override?.defaultBranch, await remoteBranchExists(preferred, remote: remote, path: path) { return preferred }
        if let configured = await output(["symbolic-ref", "--short", "refs/remotes/\(remote)/HEAD"], path: path).flatMap(Self.trimmed),
            configured.hasPrefix(remote + "/")
        {
            let name = String(configured.dropFirst(remote.count + 1))
            if GitRefValidator.isValidBranchName(name) { return name }
        }
        for candidate in Self.fallbackDefaultBranches {
            if await remoteBranchExists(candidate, remote: remote, path: path) { return candidate }
        }
        throw .defaultBranchUnknown(remote: remote)
    }

    public func resolveBase(path: String, override: GitRemoteOverride? = nil) async throws(GitRemoteError) -> GitRemoteBase {
        let remote = try await resolveRemote(path: path, override: override)
        return GitRemoteBase(remote: remote, branch: try await resolveDefaultBranch(path: path, remote: remote, override: override))
    }

    public func defaultRemoteBranch(path: String) async -> String? {
        try? await resolveDefaultBranch(path: path, remote: Self.fallbackRemoteName)
    }

    private func upstreamRemote(path: String) async -> String? {
        let format = "--format=%(HEAD)|%(upstream:remotename)"
        guard let listing = await output(["for-each-ref", format, "refs/heads"], path: path) else { return nil }
        let current = listing.split(whereSeparator: \.isNewline).first { $0.hasPrefix("*|") }
        return current.map { String($0.dropFirst(2)) }.flatMap(Self.trimmed)
    }

    private func remoteBranchExists(_ branch: String, remote: String, path: String) async -> Bool {
        guard GitRefValidator.isValidBranchName(branch) else { return false }
        return await output(["rev-parse", "--verify", "--quiet", "refs/remotes/\(remote)/\(branch)"], path: path).flatMap(Self.trimmed) != nil
    }

    private static func trimmed(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
