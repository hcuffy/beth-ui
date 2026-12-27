import Foundation

struct RepositoryRiskInspector: Sendable {
    typealias Execute = @Sendable (CommandRequest) async throws -> CommandResult

    private static let maximumDepth = 8
    private static let gitlinkMode = "160000 "
    private static let worktreeKey = "core.worktree"

    let execute: Execute

    func inspect(path: String) async throws -> RepositoryRisk? {
        var scan = Scan()
        try await inspect(Target(path: path, location: ""), into: &scan)
        return risk(from: scan)
    }

    private func risk(from scan: Scan) -> RepositoryRisk? {
        guard !scan.findings.isEmpty else { return nil }
        let isConfigOnly = scan.parts.count == 1 && scan.rootConfigFingerprint != nil
        let fingerprint = isConfigOnly ? scan.rootConfigFingerprint : nil
        return RepositoryRisk(fingerprint: fingerprint ?? Digest.hex(scan.parts.joined(separator: "\0")), findings: scan.findings)
    }

    private struct Target {
        let path: String
        let location: String

        func nested(_ name: String) -> Target {
            Target(path: "\(path)/\(name)", location: location.isEmpty ? name : "\(location)/\(name)")
        }
    }

    private struct Scan {
        var parts: [String] = []
        var findings: [RepositoryRiskFinding] = []
        var rootConfigFingerprint: String?
        var visited: Set<String> = []
        var depth = 0
    }

    private func inspect(_ target: Target, into scan: inout Scan) async throws {
        let resolved = URL(fileURLWithPath: target.path).resolvingSymlinksInPath().path
        guard scan.visited.insert(resolved).inserted else { return }
        guard scan.depth <= Self.maximumDepth else {
            throw GitReadError.commandFailed("Nested repositories are too deep for Beth to check: \(target.location)")
        }
        try await checkOpens(target)
        let request = GitInvocation.request(GitInvocation.configProbeArguments, path: target.path)
        let probe = try GitInvocation.configProbe(from: await execute(request))
        if let probe { addConfig(try await relevant(probe.entries, in: target), of: target, into: &scan) }
        try await addHooks(of: target, commonDirectory: try await commonDirectory(path: target.path), into: &scan)
        for name in try await nestedRepositories(path: target.path) {
            scan.depth += 1
            try await inspect(target.nested(name), into: &scan)
            scan.depth -= 1
        }
    }

    private func checkOpens(_ target: Target) async throws {
        guard !target.location.isEmpty else { return }
        let result = try await execute(GitInvocation.request(["rev-parse", "--git-dir"], path: target.path))
        guard result.exitCode == 0 else {
            throw GitReadError.commandFailed(
                "git cannot open the nested repository \(target.location). Its .git may point to a folder that is missing.")
        }
    }

    private func relevant(_ entries: [GitConfigEntry], in target: Target) async throws -> [GitConfigEntry] {
        guard !target.location.isEmpty, entries.contains(where: { $0.key == Self.worktreeKey }) else { return entries }
        guard try await isOwnWorktree(path: target.path) else { return entries }
        return entries.filter { $0.key != Self.worktreeKey }
    }

    private func isOwnWorktree(path: String) async throws -> Bool {
        let request = GitInvocation.request(["rev-parse", "--path-format=absolute", "--show-toplevel"], path: path)
        let result = try await execute(request)
        guard result.exitCode == 0, let topLevel = result.standardOutput.split(whereSeparator: \.isNewline).first else { return false }
        guard let actual = Self.realPath(String(topLevel)), let expected = Self.realPath(path) else { return false }
        return actual == expected
    }

    private static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private func addConfig(_ entries: [GitConfigEntry], of target: Target, into scan: inout Scan) {
        guard !entries.isEmpty else { return }
        let fingerprint = GitConfigProbe(entries: entries).fingerprint
        if target.location.isEmpty { scan.rootConfigFingerprint = fingerprint }
        scan.parts.append("config\0\(target.location)\0\(fingerprint)")
        scan.findings += entries.map { .config($0, location: target.location) }
    }

    private func addHooks(of target: Target, commonDirectory: String, into scan: inout Scan) async throws {
        let request = GitInvocation.request(["config", "-z", "--show-scope", "--type=path", "--get-all", "core.hooksPath"], path: target.path)
        let fields = try await execute(request).standardOutput.split(separator: "\0").map(String.init)
        let configured = stride(from: 0, to: fields.count - fields.count % 2, by: 2)
            .map { GitConfigEntry(scope: fields[$0], key: "core.hooksPath", value: fields[$0 + 1]) }
            .last { $0.scope != "command" }
        let hooksLocation = RepositoryHooksLocation(repositoryPath: target.path, commonDirectory: commonDirectory, configured: configured)
        for hook in try hooksLocation.executableHooks() {
            scan.parts.append("hook\0\(target.location)\0\(hook.name)\0\(hook.contentHash)")
            let detail = "Runs during git actions. SHA-256 \(hook.contentHash.prefix(12))"
            scan.findings.append(RepositoryRiskFinding(location: target.location, title: "Executable hook \(hook.name)", detail: detail))
        }
    }

    private func commonDirectory(path: String) async throws -> String {
        let request = GitInvocation.request(["rev-parse", "--path-format=absolute", "--git-common-dir"], path: path)
        let lines = try await successfulOutput(request).split(whereSeparator: \.isNewline)
        return lines.first.map(String.init) ?? path + "/.git"
    }

    func incomingRisk(path: String, revisions: [String]) async throws -> RepositoryRisk? {
        let indexed = Set(try await nestedRepositories(path: path))
        var scan = Scan()
        for revision in revisions {
            for name in try await gitlinks(path: path, revision: revision) where !indexed.contains(name) {
                try await inspect(Target(path: path, location: "").nested(name), into: &scan)
            }
        }
        return risk(from: scan)
    }

    private func gitlinks(path: String, revision: String) async throws -> [String] {
        let listing = try await execute(GitInvocation.request(["ls-tree", "-r", "-z", "--full-tree", revision, "--"], path: path))
        if listing.exitCode == 0 { return populated(Self.gitlinkNames(listing.standardOutput), path: path) }
        let exists = try await execute(GitInvocation.request(["rev-parse", "--verify", "--quiet", revision], path: path))
        guard exists.exitCode != 0 else {
            throw GitReadError.commandFailed(listing.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return []
    }

    private func nestedRepositories(path: String) async throws -> [String] {
        let request = GitInvocation.request(["ls-files", "--stage", "--sparse", "-z"], path: path)
        return populated(Self.gitlinkNames(try await successfulOutput(request)), path: path)
    }

    private static func gitlinkNames(_ output: String) -> [String] {
        output.split(separator: "\0").compactMap { record in
            guard record.hasPrefix(gitlinkMode), let tab = record.firstIndex(of: "\t") else { return nil }
            return String(record[record.index(after: tab)...])
        }
    }

    private func populated(_ names: [String], path: String) -> [String] {
        Set(names).sorted().filter { FileManager.default.fileExists(atPath: "\(path)/\($0)/.git") }
    }

    private func successfulOutput(_ request: CommandRequest) async throws -> String {
        let result = try await execute(request)
        guard result.exitCode == 0 else {
            throw GitReadError.commandFailed(result.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result.standardOutput
    }
}
