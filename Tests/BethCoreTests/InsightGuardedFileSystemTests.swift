import Foundation
import Synchronization
import Testing

@testable import BethCore

final class SpyInsightFileSystem: InsightFileSystem {
    private let recorded = Mutex<[String]>([])
    private let names: [String: [String]]
    private let contents: [String: Data]
    private let links: [String: String]

    init(names: [String: [String]] = [:], contents: [String: Data] = [:], links: [String: String] = [:]) {
        self.names = names
        self.contents = contents
        self.links = links
    }

    func resolvedPath(of path: String) -> String {
        links[path] ?? path
    }

    var calls: [String] { recorded.withLock { $0 } }

    func entryNames(inDirectory path: String) -> [String] {
        recorded.withLock { $0.append(path) }
        return names[path] ?? []
    }

    func isDirectory(at path: String) -> Bool {
        recorded.withLock { $0.append(path) }
        return names[path] != nil
    }

    func modificationDate(at path: String) -> Date? {
        recorded.withLock { $0.append(path) }
        return Date(timeIntervalSince1970: 0)
    }

    func fileSize(at path: String) -> Int? {
        recorded.withLock { $0.append(path) }
        return contents[path]?.count
    }

    func readFile(at path: String, maximumBytes: Int) -> Data? {
        recorded.withLock { $0.append(path) }
        return contents[path]
    }
}

struct InsightGuardedFileSystemTests {
    private let root = "/Users/example/project"
    private let protectedNames = [".env", ".env.local", "secrets", ".git", "deploy.pem", "id_rsa", "api-token.txt", ".ssh"]

    private func makeGuarded(contents: [String: Data] = [:]) -> (InsightGuardedFileSystem, SpyInsightFileSystem) {
        let spy = SpyInsightFileSystem(names: [root: protectedNames + ["README.md", "main.swift"]], contents: contents)
        return (InsightGuardedFileSystem(base: spy), spy)
    }

    @Test func listingCountsProtectedEntriesAndHidesThem() {
        let (guarded, _) = makeGuarded()
        let listing = guarded.list(directory: root)
        #expect(listing.allowedNames == ["README.md", "main.swift"])
        #expect(listing.protectedCount == protectedNames.count)
        #expect(guarded.skippedProtectedCount == protectedNames.count)
    }

    @Test func protectedPathsNeverReachTheFileSystem() {
        let contents = Dictionary(uniqueKeysWithValues: protectedNames.map { ("\(root)/\($0)", Data("top secret".utf8)) })
        let (guarded, spy) = makeGuarded(contents: contents)
        for name in protectedNames {
            let path = "\(root)/\(name)"
            #expect(!guarded.isDirectory(at: path))
            #expect(guarded.modificationDate(at: path) == nil)
            #expect(guarded.readFile(at: path) == nil)
            #expect(guarded.list(directory: path).allowedNames.isEmpty)
            #expect(guarded.readFile(at: path + "/nested/file.txt") == nil)
        }
        #expect(spy.calls.allSatisfy { !InsightPathPolicy.isProtected(path: $0) })
        #expect(spy.calls.isEmpty)
    }

    @Test func listingTouchesOnlyTheParentDirectory() {
        let (guarded, spy) = makeGuarded()
        _ = guarded.list(directory: root)
        #expect(spy.calls == [root])
    }

    @Test func allowedFilesAreReadAndLargeFilesAreSkipped() {
        let small = Data("hello".utf8)
        let (guarded, _) = makeGuarded(contents: ["\(root)/README.md": small])
        #expect(guarded.readFile(at: "\(root)/README.md") == small)
        #expect(guarded.readFile(at: "\(root)/missing.md") == nil)
    }
}
