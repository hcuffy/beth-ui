import Foundation

public struct ConflictContextReader: Sendable {
    private let queries: GitRepositoryQueries

    public init(queries: GitRepositoryQueries) {
        self.queries = queries
    }

    public func read(repositoryPath: String, operation: RepositoryOperation, currentBranch: String) async -> ConflictLabelContext {
        var context = ConflictLabelContext(operation: operation, currentBranch: currentBranch)
        guard let gitDirectory = RepositoryOperationDetector.gitDirectory(forRepositoryAt: repositoryPath) else { return context }
        func contents(_ name: String) -> String? {
            (try? String(contentsOfFile: gitDirectory + "/" + name, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        switch operation {
        case .merge:
            let head = contents("MERGE_HEAD")?.split(separator: "\n").first.map(String.init) ?? ""
            let branch = contents("MERGE_MSG").flatMap(Self.mergedName(fromMessage:))
            context.incomingName = branch ?? String(head.prefix(GitOutputParser.shortShaLength))
        case .rebase:
            let directory = FileManager.default.fileExists(atPath: gitDirectory + "/rebase-merge") ? "rebase-merge" : "rebase-apply"
            if let branch = contents(directory + "/head-name"), branch.hasPrefix("refs/heads/") {
                context.currentBranch = String(branch.dropFirst("refs/heads/".count))
            }
            let onto = contents(directory + "/onto") ?? ""
            context.upstreamName =
                await queries.branchName(pointingAt: onto, path: repositoryPath) ?? String(onto.prefix(GitOutputParser.shortShaLength))
            let picked = contents("REBASE_HEAD") ?? contents("rebase-merge/stopped-sha") ?? contents("rebase-apply/original-commit")
            context.commit = await picked.asyncFlatMap { await queries.commit(named: $0, path: repositoryPath) }
        case .cherryPick, .revert:
            let head = contents(operation == .revert ? "REVERT_HEAD" : "CHERRY_PICK_HEAD")
            context.commit = await head.asyncFlatMap { await queries.commit(named: $0, path: repositoryPath) }
        }
        return context
    }

    public static func mergedName(fromMessage message: String) -> String? {
        guard let firstLine = message.split(separator: "\n").first else { return nil }
        for prefix in ["Merge branch '", "Merge remote-tracking branch '", "Merge tag '"] where firstLine.hasPrefix(prefix) {
            let rest = firstLine.dropFirst(prefix.count)
            return rest.firstIndex(of: "'").map { String(rest[..<$0]) }
        }
        return nil
    }
}

extension Optional where Wrapped: Sendable {
    fileprivate func asyncFlatMap<Result: Sendable>(_ transform: (Wrapped) async -> Result?) async -> Result? {
        guard let self else { return nil }
        return await transform(self)
    }
}
