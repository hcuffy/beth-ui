import Foundation
import Synchronization

public struct InsightDirectoryListing: Equatable, Sendable {
    public var allowedNames: [String]
    public var protectedCount: Int
}

struct InsightRepositoryListing: Equatable, Sendable {
    var allowedNames: [String]
    var hasGitEntry: Bool
}

public final class InsightGuardedFileSystem: Sendable {
    public static let maximumFileBytes = 20 * 1024 * 1024

    private let base: any InsightFileSystem
    private let protectedCounter = Mutex(0)

    public init(base: any InsightFileSystem) {
        self.base = base
    }

    public var skippedProtectedCount: Int { protectedCounter.withLock { $0 } }

    public func list(directory path: String) -> InsightDirectoryListing {
        guard isAllowed(path) else {
            return InsightDirectoryListing(allowedNames: [], protectedCount: 1)
        }
        var allowed: [String] = []
        var skipped = 0
        for name in base.entryNames(inDirectory: path) {
            if InsightPathPolicy.isProtectedName(name) { skipped += 1 } else { allowed.append(name) }
        }
        protectedCounter.withLock { $0 += skipped }
        return InsightDirectoryListing(allowedNames: allowed.sorted(), protectedCount: skipped)
    }

    func listRepositoryCandidates(directory path: String) -> InsightRepositoryListing {
        guard isAllowed(path) else { return InsightRepositoryListing(allowedNames: [], hasGitEntry: false) }
        var allowed: [String] = []
        var hasGitEntry = false
        var skipped = 0
        for name in base.entryNames(inDirectory: path) {
            if name == ".git" {
                hasGitEntry = true
            } else if InsightPathPolicy.isProtectedName(name) {
                skipped += 1
            } else {
                allowed.append(name)
            }
        }
        protectedCounter.withLock { $0 += skipped }
        return InsightRepositoryListing(allowedNames: allowed.sorted(), hasGitEntry: hasGitEntry)
    }

    public func isDirectory(at path: String) -> Bool {
        guard isAllowed(path) else { return false }
        return base.isDirectory(at: path)
    }

    public func modificationDate(at path: String) -> Date? {
        guard isAllowed(path) else { return nil }
        return base.modificationDate(at: path)
    }

    public func readablePath(_ path: String) -> String? {
        guard isAllowed(path), base.modificationDate(at: path) != nil else { return nil }
        return base.resolvedPath(of: path)
    }

    public func readableSize(at path: String) -> Int? {
        guard isAllowed(path) else { return nil }
        return base.fileSize(at: path)
    }

    public func readFile(at path: String) -> Data? {
        guard isAllowed(path) else { return nil }
        guard let size = base.fileSize(at: path), size <= Self.maximumFileBytes else { return nil }
        return base.readFile(at: path, maximumBytes: Self.maximumFileBytes)
    }

    private func isAllowed(_ path: String) -> Bool {
        let isProtected = InsightPathPolicy.isProtected(path: path) || InsightPathPolicy.isProtected(path: base.resolvedPath(of: path))
        guard isProtected else { return true }
        protectedCounter.withLock { $0 += 1 }
        return false
    }
}
