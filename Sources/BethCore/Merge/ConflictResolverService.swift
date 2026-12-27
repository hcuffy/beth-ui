import Foundation

public enum ConflictFileChoice: Sendable, Equatable {
    case useOurs
    case useTheirs
    case delete
}

public struct ConflictResolverService: Sendable {
    static let literal = ["--literal-pathspecs"]

    public let actions: GitActionService
    public let queries: GitRepositoryQueries
    public let backups: ConflictBackupStore

    public init(actions: GitActionService, queries: GitRepositoryQueries, backups: ConflictBackupStore = ConflictBackupStore()) {
        self.actions = actions
        self.queries = queries
        self.backups = backups
    }

    public func applyResult(_ text: String, file: String, in repository: GitRepository) async -> GitActionOutcome {
        if let refusal = GitActionService.refusal(for: repository) {
            return .refused(refusal)
        }
        guard let url = Self.safeUrl(for: file, repositoryPath: repository.path) else {
            return .refused("\"\(file)\" is outside the repository.")
        }
        if let refusal = await actions.writeRefusal(path: repository.path) {
            return .refused(refusal)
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

    public func resolveWholeFile(_ choice: ConflictFileChoice, file: String, in repository: GitRepository) async -> GitActionOutcome {
        if let refusal = GitActionService.refusal(for: repository) {
            return .refused(refusal)
        }
        guard Self.safeUrl(for: file, repositoryPath: repository.path) != nil else {
            return .refused("\"\(file)\" is outside the repository.")
        }
        if choice == .delete {
            return await actions.run(Self.literal + ["rm", "--", file], path: repository.path)
        }
        let side = choice == .useOurs ? "--ours" : "--theirs"
        let checkout = await actions.run(Self.literal + ["checkout", side, "--", file], path: repository.path)
        guard case .succeeded = checkout else { return checkout }
        return await actions.run(Self.literal + ["add", "--", file], path: repository.path)
    }

    public func finish(_ operation: RepositoryOperation, in repository: GitRepository) async -> GitActionOutcome {
        await actions.perform(.continueOperation(operation), in: repository)
    }

    public static func safeUrl(for file: String, repositoryPath: String) -> URL? {
        let components = file.split(separator: "/", omittingEmptySubsequences: false)
        guard !file.isEmpty, !file.hasPrefix("/"), !components.contains(where: { [".", "..", ""].contains($0) || $0.lowercased() == ".git" })
        else { return nil }
        let manager = FileManager.default
        let root = URL(fileURLWithPath: repositoryPath, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
        let candidate = root.appendingPathComponent(file).standardizedFileURL
        let parent = candidate.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        guard isInside(parent, root: root) else { return nil }
        let resolvedParent = parent.appendingPathComponent(candidate.lastPathComponent)
        let isSymbolicLink = (try? manager.destinationOfSymbolicLink(atPath: resolvedParent.path)) != nil
        guard isSymbolicLink || manager.fileExists(atPath: resolvedParent.path) else { return resolvedParent }
        let resolved = resolvedParent.resolvingSymlinksInPath().standardizedFileURL
        return isInside(resolved, root: root) && resolved.path != root.path ? resolved : nil
    }

    private static func isInside(_ url: URL, root: URL) -> Bool {
        url.path == root.path || url.path.hasPrefix(root.path + "/")
    }
}
