import CryptoKit
import Foundation

public struct ConflictBackupStore: Sendable {
    public static let keepCount = 20

    public static var defaultRootDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Beth/backups", isDirectory: true)
    }

    private let rootDirectory: URL
    private let now: @Sendable () -> Date

    public init(rootDirectory: URL = ConflictBackupStore.defaultRootDirectory, now: @escaping @Sendable () -> Date = { Date() }) {
        self.rootDirectory = rootDirectory
        self.now = now
    }

    public func repositoryDirectory(forRepositoryPath path: String) -> URL {
        let digest = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        return rootDirectory.appendingPathComponent(digest, isDirectory: true)
    }

    public func displayPath(forRepositoryPath path: String) -> String {
        let full = repositoryDirectory(forRepositoryPath: path).path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return full.hasPrefix(home + "/") ? "~" + full.dropFirst(home.count) : full
    }

    public func backup(fileAt url: URL, relativePath: String, repositoryPath: String) throws -> URL? {
        guard let contents = FileManager.default.contents(atPath: url.path) else { return nil }
        let repositoryDirectory = repositoryDirectory(forRepositoryPath: repositoryPath)
        let stampDirectory = try uniqueStampDirectory(in: repositoryDirectory)
        let target = stampDirectory.appendingPathComponent(relativePath)
        try makePrivateDirectories(target.deletingLastPathComponent(), below: rootDirectory.deletingLastPathComponent())
        guard FileManager.default.createFile(atPath: target.path, contents: contents, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        prune(repositoryDirectory)
        return target
    }

    public func backupNames(forRepositoryPath path: String) -> [String] {
        let names = try? FileManager.default.contentsOfDirectory(atPath: repositoryDirectory(forRepositoryPath: path).path)
        return (names ?? []).sorted()
    }

    private func uniqueStampDirectory(in repositoryDirectory: URL) throws -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: now())
        var candidate = repositoryDirectory.appendingPathComponent(stamp, isDirectory: true)
        var counter = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = repositoryDirectory.appendingPathComponent("\(stamp)-\(counter)", isDirectory: true)
            counter += 1
        }
        return candidate
    }

    private func makePrivateDirectories(_ directory: URL, below base: URL) throws {
        var missing: [URL] = []
        var current = directory
        while !FileManager.default.fileExists(atPath: current.path), current.path != base.path, current.path != "/" {
            missing.append(current)
            current = current.deletingLastPathComponent()
        }
        for url in missing.reversed() {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
    }

    private func prune(_ repositoryDirectory: URL) {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: repositoryDirectory.path)) ?? []).sorted()
        for name in names.dropLast(Self.keepCount) {
            try? FileManager.default.removeItem(at: repositoryDirectory.appendingPathComponent(name))
        }
    }
}
