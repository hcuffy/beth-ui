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
        var mainRepository: MainRepository?
    }

    private struct MainRepository {
        let commonDirectory: String?
        let localEntries: [String: [GitConfigEntry]]
        let hooks: Set<RepositoryHook>
    }

    private func inspect(_ target: Target, into scan: inout Scan) async throws {
        let resolved = URL(fileURLWithPath: target.path).resolvingSymlinksInPath().path
        guard scan.visited.insert(resolved).inserted else { return }
        guard scan.depth <= Self.maximumDepth else {
            throw GitReadError.commandFailed("Nested repositories are too deep for Beth to check: \(target.location)")
        }
        try await checkOpens(target)
        let entries = try await configEntries(path: target.path)
        let common = try await commonDirectory(path: target.path)
        let shared = scan.mainRepository.flatMap { Self.realPath(common) == $0.commonDirectory ? $0 : nil }
        let local = Self.localEntriesByKey(entries)
        let ownEntries = try await relevant(entries, in: target)
            .filter { $0.scope != "local" || local[$0.key] != shared?.localEntries[$0.key] }
        addConfig(ownEntries, of: target, into: &scan)
        for hook in try await hooks(of: target.path, commonDirectory: common) where shared?.hooks.contains(hook) != true {
            add(hook, of: target, into: &scan)
        }
        for name in try await children(of: target.path, isIncoming: scan.mainRepository != nil) {
            scan.depth += 1
            try await inspect(target.nested(name), into: &scan)
            scan.depth -= 1
        }
    }

    private func configEntries(path: String) async throws -> [GitConfigEntry] {
        let request = GitInvocation.request(GitInvocation.configProbeArguments, path: path)
        return try GitInvocation.configProbe(from: await execute(request))?.entries ?? []
    }

    private static func localEntriesByKey(_ entries: [GitConfigEntry]) -> [String: [GitConfigEntry]] {
        Dictionary(grouping: entries.filter { $0.scope == "local" }, by: \.key)
    }

    private func children(of path: String, isIncoming: Bool) async throws -> [String] {
        let indexed = try await nestedRepositories(path: path)
        guard isIncoming else { return indexed }
        return Set(indexed + (try await repositoriesOutsideIndex(path: path))).sorted()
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
        guard !target.location.isEmpty else { return entries }
        let active = entries.filter { !Self.isDisabledMonitor($0) }
        guard active.contains(where: { $0.key == Self.worktreeKey }) else { return active }
        guard try await isOwnWorktree(path: target.path) else { return active }
        return active.filter { $0.key != Self.worktreeKey }
    }

    private static func isDisabledMonitor(_ entry: GitConfigEntry) -> Bool {
        entry.key == "core.fsmonitor" && ["false", "no", "off", "0"].contains(entry.value.lowercased())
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

    private func hooks(of path: String, commonDirectory: String) async throws -> [RepositoryHook] {
        let request = GitInvocation.request(["config", "-z", "--show-scope", "--type=path", "--get-all", "core.hooksPath"], path: path)
        let fields = try await execute(request).standardOutput.split(separator: "\0").map(String.init)
        let configured = stride(from: 0, to: fields.count - fields.count % 2, by: 2)
            .map { GitConfigEntry(scope: fields[$0], key: "core.hooksPath", value: fields[$0 + 1]) }
            .last { $0.scope != "command" }
        let location = RepositoryHooksLocation(repositoryPath: path, commonDirectory: commonDirectory, configured: configured)
        return try location.executableHooks()
    }

    private func add(_ hook: RepositoryHook, of target: Target, into scan: inout Scan) {
        scan.parts.append("hook\0\(target.location)\0\(hook.name)\0\(hook.contentHash)")
        let detail = "Runs during git actions. SHA-256 \(hook.contentHash.prefix(12))"
        scan.findings.append(RepositoryRiskFinding(location: target.location, title: "Executable hook \(hook.name)", detail: detail))
    }

    private func commonDirectory(path: String) async throws -> String {
        let request = GitInvocation.request(["rev-parse", "--path-format=absolute", "--git-common-dir"], path: path)
        let lines = try await successfulOutput(request).split(whereSeparator: \.isNewline)
        return lines.first.map(String.init) ?? path + "/.git"
    }

    func incomingRisk(path: String, revisions: [String]) async throws -> RepositoryRisk? {
        let indexed = Set(try await nestedRepositories(path: path))
        var names = Set(try await repositoriesOutsideIndex(path: path)).subtracting(indexed)
        for revision in revisions {
            names.formUnion(try await gitlinks(path: path, revision: revision).filter { !indexed.contains($0) })
        }
        guard !names.isEmpty else { return nil }
        var scan = Scan()
        scan.mainRepository = try await mainRepository(path: path)
        scan.depth = 1
        for name in names.sorted() {
            try await inspect(Target(path: path, location: "").nested(name), into: &scan)
        }
        return risk(from: scan)
    }

    private func mainRepository(path: String) async throws -> MainRepository {
        let common = try await commonDirectory(path: path)
        let localEntries = Self.localEntriesByKey(try await configEntries(path: path))
        let hooks = try await hooks(of: path, commonDirectory: common)
        return MainRepository(commonDirectory: Self.realPath(common), localEntries: localEntries, hooks: Set(hooks))
    }

    private func repositoriesOutsideIndex(path: String) async throws -> [String] {
        let untracked = try await completeOutput(GitInvocation.request(["ls-files", "--others", "-z"], path: path))
        let tracked = try await successfulOutput(GitInvocation.request(["ls-files", "--sparse", "-z"], path: path))
        var folders: Set<Substring> = []
        for file in tracked.split(separator: "\0") {
            var rest = file.dropLast(file.hasSuffix("/") ? 1 : 0)
            if Self.isDirectory("\(path)/\(rest)") { folders.insert(rest) }
            while let slash = rest.lastIndex(of: "/") {
                rest = rest[..<slash]
                guard folders.insert(rest).inserted else { break }
            }
        }
        let nested = untracked.split(separator: "\0").filter { $0.hasSuffix("/") }.map { String($0.dropLast()) }
        return nested + populated(folders.map(String.init), path: path)
    }

    private static func isDirectory(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType == .typeDirectory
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

    private func completeOutput(_ request: CommandRequest) async throws -> String {
        let result = try await execute(request)
        guard result.exitCode == 0, result.standardError.isEmpty else {
            throw GitReadError.commandFailed(result.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result.standardOutput
    }

    private func successfulOutput(_ request: CommandRequest) async throws -> String {
        let result = try await execute(request)
        guard result.exitCode == 0 else {
            throw GitReadError.commandFailed(result.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result.standardOutput
    }
}
