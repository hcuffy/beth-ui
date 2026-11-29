import Foundation
import Testing

@testable import BethCore

struct InsightSymlinkGuardTests {
    @Test func aLinkToAProtectedFileIsNeverOpened() {
        let link = "/Users/example/project/notes.md"
        let spy = SpyInsightFileSystem(contents: [link: Data("top secret".utf8)], links: [link: "/Users/example/.ssh/id_rsa"])
        let guarded = InsightGuardedFileSystem(base: spy)
        #expect(guarded.readFile(at: link) == nil)
        #expect(guarded.modificationDate(at: link) == nil)
        #expect(spy.calls.isEmpty)
        #expect(guarded.skippedProtectedCount == 2)
    }

    @Test func realLinksIntoProtectedPlacesAreRefused() throws {
        let root = NSTemporaryDirectory() + "beth-insight-links-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: root) }
        let manager = FileManager.default
        try manager.createDirectory(atPath: root + "/.ssh", withIntermediateDirectories: true)
        try Data("key".utf8).write(to: URL(fileURLWithPath: root + "/.ssh/config"))
        try Data("value".utf8).write(to: URL(fileURLWithPath: root + "/.env"))
        try Data("hello".utf8).write(to: URL(fileURLWithPath: root + "/README.md"))
        try manager.createSymbolicLink(atPath: root + "/notes.md", withDestinationPath: root + "/.env")
        try manager.createSymbolicLink(atPath: root + "/docs", withDestinationPath: root + "/.ssh")
        let guarded = InsightGuardedFileSystem(base: RealInsightFileSystem())
        #expect(guarded.readFile(at: root + "/notes.md") == nil)
        #expect(!guarded.isDirectory(at: root + "/docs"))
        #expect(guarded.list(directory: root + "/docs").allowedNames.isEmpty)
        #expect(guarded.readFile(at: root + "/docs/config") == nil)
        #expect(guarded.readFile(at: root + "/README.md") == Data("hello".utf8))
    }
}
