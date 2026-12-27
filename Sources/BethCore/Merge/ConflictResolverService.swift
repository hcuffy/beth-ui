import Foundation

public enum ConflictFileChoice: Sendable, Equatable {
    case useOurs
    case useTheirs
    case delete
}

public struct ConflictResolverService: Sendable {
    static let literal = ["--literal-pathspecs"]
    static let changedConflictRefusal = "This conflict changed since the window opened."

    public let actions: GitActionService
    public let queries: GitRepositoryQueries
    public let backups: ConflictBackupStore

    public init(actions: GitActionService, queries: GitRepositoryQueries, backups: ConflictBackupStore = ConflictBackupStore()) {
        self.actions = actions
        self.queries = queries
        self.backups = backups
    }

    public func applyResult(_ text: String, file conflict: UnmergedFile, in repository: GitRepository) async -> GitActionOutcome {
        let file = conflict.path
        if let refusal = GitActionService.refusal(for: repository) {
            return .refused(refusal)
        }
        guard let url = Self.safeUrl(for: file, repositoryPath: repository.path) else {
            return .refused("\"\(file)\" is outside the repository.")
        }
        if let refusal = await actions.writeRefusal(path: repository.path) {
            return .refused(refusal)
        }
        guard !Self.isSymbolicLink(url) else {
            return .refused("\"\(file)\" is a symbolic link, so Beth will not write through it.")
        }
        guard await isUnchanged(conflict, path: repository.path) else {
            return .refused(Self.changedConflictRefusal)
        }
        let backup: URL?
        do {
            backup = try backups.backup(fileAt: url, relativePath: file, repositoryPath: repository.path)
        } catch {
            return .failed(GitActionFailure(message: "Could not back up \(file) first: \(error.localizedDescription)", needsCredentials: false))
        }
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
        } catch {
            return .failed(GitActionFailure(message: "Could not write \(file): \(error.localizedDescription)", needsCredentials: false))
        }
        let added = await actions.run(Self.literal + ["add", "--", file], path: repository.path)
        guard case .succeeded = added, let backup else { return added }
        return .succeeded("Staged \(file). Backup saved to \(backup.path)")
    }

    public func resolveWholeFile(_ choice: ConflictFileChoice, file conflict: UnmergedFile, in repository: GitRepository) async -> GitActionOutcome {
        let file = conflict.path
        if let refusal = GitActionService.refusal(for: repository) {
            return .refused(refusal)
        }
        guard Self.location(of: file, repositoryPath: repository.path) != nil else {
            return .refused("\"\(file)\" is outside the repository.")
        }
        guard await isUnchanged(conflict, path: repository.path) else {
            return .refused(Self.changedConflictRefusal)
        }
        if choice == .delete {
            return await actions.run(Self.literal + ["rm", "--", file], path: repository.path)
        }
        if let stage = conflict.stages[choice == .useOurs ? 2 : 3], stage.mode == UnmergedStage.submoduleMode {
            return await actions.run(["update-index", "--add", "--cacheinfo", "\(stage.mode),\(stage.object),\(file)"], path: repository.path)
        }
        let side = choice == .useOurs ? "--ours" : "--theirs"
        let checkout = await actions.run(Self.literal + ["checkout", side, "--", file], path: repository.path)
        guard case .succeeded = checkout else { return checkout }
        return await actions.run(Self.literal + ["add", "--", file], path: repository.path)
    }

    private func isUnchanged(_ conflict: UnmergedFile, path: String) async -> Bool {
        await queries.unmergedFiles(path: path).contains(conflict)
    }

    public func finish(_ operation: RepositoryOperation, in repository: GitRepository) async -> GitActionOutcome {
        await actions.perform(.continueOperation(operation), in: repository)
    }

    public static func safeUrl(for file: String, repositoryPath: String) -> URL? {
        guard let location = location(of: file, repositoryPath: repositoryPath) else { return nil }
        guard isSymbolicLink(location) || FileManager.default.fileExists(atPath: location.path) else { return location }
        let root = root(repositoryPath)
        let resolved = location.resolvingSymlinksInPath().standardizedFileURL
        return isInside(resolved, root: root) && resolved.path != root.path ? location : nil
    }

    private static func location(of file: String, repositoryPath: String) -> URL? {
        let components = file.split(separator: "/", omittingEmptySubsequences: false)
        guard !file.isEmpty, !file.hasPrefix("/"), !components.contains(where: { [".", "..", ""].contains($0) || $0.lowercased() == ".git" })
        else { return nil }
        let root = root(repositoryPath)
        let candidate = root.appendingPathComponent(file).standardizedFileURL
        let parent = candidate.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        guard isInside(parent, root: root) else { return nil }
        return parent.appendingPathComponent(candidate.lastPathComponent)
    }

    private static func root(_ repositoryPath: String) -> URL {
        URL(fileURLWithPath: repositoryPath, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
    }

    private static func isSymbolicLink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private static func isInside(_ url: URL, root: URL) -> Bool {
        url.path == root.path || url.path.hasPrefix(root.path + "/")
    }
}
