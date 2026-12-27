import CryptoKit
import Foundation

public struct GitResetSnapshot: Sendable, Equatable {
    public let head: String
    public let branch: String?
    public let dirtyFiles: [String]
    public let contentDigest: String

    public init(head: String, branch: String?, dirtyFiles: [String], contentDigest: String = "") {
        self.head = head
        self.branch = branch
        self.dirtyFiles = dirtyFiles
        self.contentDigest = contentDigest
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
        if current.contentDigest != contentDigest {
            return Self.message("The content of a changed file")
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
            let status = await rawOutput(statusArguments, path: path),
            let digest = await contentDigest(path: path)
        else { throw GitRefusal(message: "Beth could not read the state of this repository, so it did nothing.") }
        return GitResetSnapshot(
            head: head, branch: await currentBranch(path: path), dirtyFiles: GitQueryParser.parsePaths(status), contentDigest: digest)
    }

    private func contentDigest(path: String) async -> String? {
        let diff = ["diff", "--full-index", "--no-ext-diff", "--no-textconv", "--ignore-submodules=all"]
        guard let unstaged = await rawOutput(diff, path: path),
            let staged = await rawOutput(diff + ["--cached"], path: path),
            let untracked = await rawOutput(["ls-files", "--others", "--exclude-standard", "-z"], path: path)
        else { return nil }
        let metadata = GitQueryParser.parsePaths(untracked).map { Self.fileMetadata(path + "/" + $0) }
        let joined = ([unstaged, staged, untracked] + metadata).joined(separator: "\0")
        return SHA256.hash(data: Data(joined.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func fileMetadata(_ path: String) -> String {
        var info = stat()
        guard lstat(path, &info) == 0 else { return "missing" }
        return "\(info.st_mode):\(info.st_size):\(info.st_mtimespec.tv_sec).\(info.st_mtimespec.tv_nsec)"
    }

    func resetRefusal(since snapshot: GitResetSnapshot, path: String) async -> String? {
        do {
            return snapshot.refusal(comparedWith: try await resetSnapshot(path: path))
        } catch {
            return error.message
        }
    }
}
