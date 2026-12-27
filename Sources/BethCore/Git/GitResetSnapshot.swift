import Foundation

public struct GitResetSnapshot: Sendable, Equatable {
    public let head: String
    public let branch: String?
    public let dirtyFiles: [String]

    public init(head: String, branch: String?, dirtyFiles: [String]) {
        self.head = head
        self.branch = branch
        self.dirtyFiles = dirtyFiles
    }

    public func refusal(comparedWith current: GitResetSnapshot) -> String? {
        if current.branch != branch {
            return Self.message("The current branch")
        }
        if current.head != head {
            return Self.message("HEAD")
        }
        if current.dirtyFiles != dirtyFiles {
            return Self.message("The list of changed files")
        }
        return nil
    }

    private static func message(_ subject: String) -> String {
        "\(subject) changed since the reset sheet opened, so nothing was reset. Open Reset again."
    }
}

public struct GitRefusal: Error, Sendable, Equatable {
    public let message: String
}

extension GitActionService {
    public func resetSnapshot(path: String) async throws(GitRefusal) -> GitResetSnapshot {
        if let refusal = await writeRefusal(path: path) {
            throw GitRefusal(message: refusal)
        }
        let statusArguments = ["status", "--porcelain", "-z", "--untracked-files=all", "--ignore-submodules=all"]
        guard let head = await query(["rev-parse", "--verify", "HEAD"], path: path),
            let status = await rawOutput(statusArguments, path: path)
        else { throw GitRefusal(message: "Beth could not read the state of this repository, so it did nothing.") }
        return GitResetSnapshot(head: head, branch: await currentBranch(path: path), dirtyFiles: GitQueryParser.parsePaths(status))
    }

    func resetRefusal(since snapshot: GitResetSnapshot, path: String) async -> String? {
        do {
            return snapshot.refusal(comparedWith: try await resetSnapshot(path: path))
        } catch {
            return error.message
        }
    }
}
