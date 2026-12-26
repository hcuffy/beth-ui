import Foundation
import Synchronization

public final class GitChangeMatcher: Sendable {
    private static let gitMarker = "/.git"
    private static let relevantEntries: Set<String> = ["/HEAD", "/config", "/config.worktree", "/index", "/packed-refs", "/refs"]

    private let folderPath: String
    private let canonicalFolder: String
    private let owners = Mutex<[String: String]>([:])

    public init(folderPath: String) {
        self.folderPath = folderPath
        self.canonicalFolder = Self.normalized(folderPath)
    }

    public var externalDirectories: [String] {
        owners.withLock { Array($0.keys) }.filter { !$0.hasPrefix(canonicalFolder + "/") }.sorted()
    }

    public func update(gitDirectories: [String: String]) {
        let canonical = Dictionary(gitDirectories.map { (Self.normalized($0.key), $0.value) }) { first, _ in first }
        owners.withLock { $0 = canonical }
    }

    public func affectedRepositoryPaths(in changedPaths: [String]) -> Set<String> {
        let known = owners.withLock { $0 }
        var result = Set<String>()
        for rawPath in changedPaths {
            let path = Self.trimmed(rawPath)
            for (gitDirectory, repositoryPath) in known where Self.isRelevant(path, below: gitDirectory) {
                result.insert(repositoryPath)
            }
            if let repositoryPath = unknownRepositoryPath(for: path) {
                result.insert(repositoryPath)
            }
        }
        return result
    }

    public static func normalized(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }

    private func unknownRepositoryPath(for path: String) -> String? {
        var searchRange = path.startIndex..<path.endIndex
        while let range = path.range(of: Self.gitMarker, range: searchRange) {
            let relative = String(path[range.upperBound...])
            if relative.isEmpty || relative.hasPrefix("/") {
                return repositoryPath(beforeMarker: String(path[..<range.lowerBound]), relative: relative)
            }
            searchRange = range.upperBound..<path.endIndex
        }
        return nil
    }

    private func repositoryPath(beforeMarker prefix: String, relative: String) -> String? {
        let repositoryUrl = URL(fileURLWithPath: prefix)
        guard repositoryUrl.deletingLastPathComponent().path == canonicalFolder, Self.isRelevant(relative: relative) else {
            return nil
        }
        return URL(fileURLWithPath: folderPath).appendingPathComponent(repositoryUrl.lastPathComponent).path
    }

    private static func isRelevant(_ path: String, below gitDirectory: String) -> Bool {
        if path == gitDirectory {
            return true
        }
        guard path.hasPrefix(gitDirectory + "/") else { return false }
        return isRelevant(relative: String(path.dropFirst(gitDirectory.count)))
    }

    private static func isRelevant(relative: String) -> Bool {
        guard !relative.hasSuffix(".lock") else { return false }
        return relative.isEmpty || relevantEntries.contains(relative) || relative.hasPrefix("/refs/")
    }

    private static func trimmed(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
