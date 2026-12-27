import Foundation

struct RepositoryRiskInspector: Sendable {
    typealias Execute = @Sendable (CommandRequest) async throws -> CommandResult

    private static let maximumDepth = 8
    private static let gitlinkMode = "160000 "

    let execute: Execute

    func inspect(path: String) async throws -> RepositoryRisk? {
        var scan = Scan()
        try await inspect(Target(path: path, location: ""), into: &scan)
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
        guard scan.depth <= Self.maximumDepth, scan.visited.insert(resolved).inserted else { return }
        let request = GitInvocation.request(GitInvocation.configProbeArguments, path: target.path)
        let probe = try GitInvocation.configProbe(from: await execute(request))
        let directories = try await gitDirectories(path: target.path)
        if let probe { addConfig(Self.relevant(probe.entries, in: target, gitDirectory: directories.git), of: target, into: &scan) }
        try await addHooks(of: target, commonDirectory: directories.common, into: &scan)
        for name in try await nestedRepositories(path: target.path) {
            scan.depth += 1
            try await inspect(target.nested(name), into: &scan)
            scan.depth -= 1
        }
    }

    private static func relevant(_ entries: [GitConfigEntry], in target: Target, gitDirectory: String) -> [GitConfigEntry] {
        target.location.isEmpty ? entries : entries.filter { !isOwnWorktree($0, path: target.path, gitDirectory: gitDirectory) }
    }

    private func addConfig(_ entries: [GitConfigEntry], of target: Target, into scan: inout Scan) {
        guard !entries.isEmpty else { return }
        let fingerprint = GitConfigProbe(entries: entries).fingerprint
        if target.location.isEmpty { scan.rootConfigFingerprint = fingerprint }
        scan.parts.append("config\0\(target.location)\0\(fingerprint)")
        scan.findings += entries.map { .config($0, location: target.location) }
    }

    private static func isOwnWorktree(_ entry: GitConfigEntry, path: String, gitDirectory: String) -> Bool {
        guard entry.key == "core.worktree" else { return false }
        let base = URL(fileURLWithPath: gitDirectory, isDirectory: true)
        let target = URL(fileURLWithPath: entry.value, relativeTo: base).resolvingSymlinksInPath().path
        return target == URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }

    private func addHooks(of target: Target, commonDirectory: String, into scan: inout Scan) async throws {
        let request = GitInvocation.request(["config", "-z", "--show-scope", "--type=path", "--get-all", "core.hooksPath"], path: target.path)
        let fields = try await execute(request).standardOutput.split(separator: "\0").map(String.init)
        let configured = stride(from: 0, to: fields.count - fields.count % 2, by: 2)
            .map { GitConfigEntry(scope: fields[$0], key: "core.hooksPath", value: fields[$0 + 1]) }
            .last { $0.scope != "command" }
        let hooksLocation = RepositoryHooksLocation(repositoryPath: target.path, commonDirectory: commonDirectory, configured: configured)
        for hook in hooksLocation.executableHooks() {
            scan.parts.append("hook\0\(target.location)\0\(hook.name)\0\(hook.contentHash)")
            let detail = "Runs during git actions. SHA-256 \(hook.contentHash.prefix(12))"
            scan.findings.append(RepositoryRiskFinding(location: target.location, title: "Executable hook \(hook.name)", detail: detail))
        }
    }

    private func gitDirectories(path: String) async throws -> (git: String, common: String) {
        let request = GitInvocation.request(["rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir"], path: path)
        let lines = try await successfulOutput(request).split(whereSeparator: \.isNewline).map(String.init)
        let fallback = path + "/.git"
        return (lines.first ?? fallback, lines.count > 1 ? lines[1] : fallback)
    }

    private func nestedRepositories(path: String) async throws -> [String] {
        let request = GitInvocation.request(["ls-files", "--stage", "--sparse", "-z"], path: path)
        let names = try await successfulOutput(request).split(separator: "\0").compactMap { record -> String? in
            guard record.hasPrefix(Self.gitlinkMode), let tab = record.firstIndex(of: "\t") else { return nil }
            return String(record[record.index(after: tab)...])
        }
        return Set(names).sorted().filter { FileManager.default.fileExists(atPath: "\(path)/\($0)/.git") }
    }

    private func successfulOutput(_ request: CommandRequest) async throws -> String {
        let result = try await execute(request)
        guard result.exitCode == 0 else {
            throw GitReadError.commandFailed(result.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result.standardOutput
    }
}
