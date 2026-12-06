import Foundation
import Testing

@testable import BethCore

struct TranscriptIncrementalTests {
    private func info(_ path: String) -> TranscriptFileInfo? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        return TranscriptFileInfo(
            path: path,
            inode: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0,
            size: (attributes[.size] as? NSNumber)?.uint64Value ?? 0,
            modified: Date()
        )
    }

    private func advance(_ path: String, from cursor: TranscriptCursor?) -> TranscriptCursor? {
        info(path).flatMap { TranscriptFileReader.advance($0, from: cursor) }
    }

    private func append(_ text: String, to path: String) throws {
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }

    @Test func incrementalParseEqualsFullParse() throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let path = directory + "/a.jsonl"
        let lines = [
            SessionFixtures.user("Start the task", branch: "main"),
            SessionFixtures.toolUse(),
            SessionFixtures.toolResult(),
            SessionFixtures.user("Next step", branch: "feature/y"),
            SessionFixtures.assistant("All done here."),
        ]
        let head = lines.prefix(2).joined(separator: "\n") + "\n"
        let split = lines[2]
        FileManager.default.createFile(atPath: path, contents: Data((head + String(split.prefix(10))).utf8))
        var cursor = try #require(advance(path, from: nil))
        #expect(cursor.parser.summary.lastActivity == .toolPending)
        try append(String(split.dropFirst(10)) + "\n" + lines.dropFirst(3).joined(separator: "\n") + "\n", to: path)
        cursor = try #require(advance(path, from: cursor))
        let full = try #require(advance(path, from: nil))
        #expect(cursor.parser.summary == full.parser.summary)
        #expect(cursor.offset == full.offset)
        #expect(cursor.parser.summary.branch == "feature/y")
        #expect(cursor.parser.summary.lastActivity == .assistantReply)
    }

    @Test func replacedFileTriggersFullReparse() throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let path = directory + "/a.jsonl"
        FileManager.default.createFile(atPath: path, contents: Data((SessionFixtures.user("Old") + "\n").utf8))
        let cursor = try #require(advance(path, from: nil))
        try FileManager.default.removeItem(atPath: path)
        FileManager.default.createFile(atPath: path, contents: Data((SessionFixtures.user("Brand new") + "\n").utf8))
        let next = try #require(advance(path, from: cursor))
        #expect(next.parser.summary.firstUserText == "Brand new")
    }

    @Test func indexerFindsConfigsAndSkipsOldFiles() async throws {
        let home = SessionFixtures.makeTemporaryDirectory()
        let work = home + "/.claude-work/projects/-work-alpha"
        let plain = home + "/.claude/projects/-work-beta"
        for directory in [work, plain, home + "/.claude-notes.json.d"] {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        }
        FileManager.default.createFile(atPath: home + "/.claude.json", contents: Data())
        FileManager.default.createFile(
            atPath: work + "/\(SessionFixtures.firstId).jsonl", contents: Data((SessionFixtures.user("Work task") + "\n").utf8))
        FileManager.default.createFile(
            atPath: plain + "/\(SessionFixtures.secondId).jsonl", contents: Data((SessionFixtures.user("Plain task") + "\n").utf8))
        FileManager.default.createFile(atPath: plain + "/not-a-uuid.jsonl", contents: Data((SessionFixtures.user("Bad name") + "\n").utf8))
        let oldPath = plain + "/\(SessionFixtures.thirdId).jsonl"
        FileManager.default.createFile(atPath: oldPath, contents: Data((SessionFixtures.user("Old task") + "\n").utf8))
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-40 * 86400)], ofItemAtPath: oldPath)
        let indexer = SessionIndexer(discovery: SessionDiscovery(homeDirectory: home))
        let index = await indexer.refresh()
        let labels = Dictionary(uniqueKeysWithValues: index.sessions.map { ($0.summary.title, $0.config.label) })
        #expect(labels == ["Work task": "work", "Plain task": "default"])
        #expect(index.configs.map(\.label).contains("work"))
        #expect(!index.configs.map(\.path).contains(home + "/.claude.json"))
    }

    @Test func indexerRechecksOldFilesOnlyAfterTheRecheckInterval() async throws {
        let home = SessionFixtures.makeTemporaryDirectory()
        let folder = home + "/.claude/projects/-work-gamma"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let path = folder + "/\(SessionFixtures.firstId).jsonl"
        FileManager.default.createFile(atPath: path, contents: Data((SessionFixtures.user("Resumed task") + "\n").utf8))
        let start = Date()
        try FileManager.default.setAttributes([.modificationDate: start.addingTimeInterval(-40 * 86400)], ofItemAtPath: path)
        let indexer = SessionIndexer(discovery: SessionDiscovery(homeDirectory: home))
        #expect(await indexer.refresh(now: start).sessions.isEmpty)
        try FileManager.default.setAttributes([.modificationDate: start], ofItemAtPath: path)
        #expect(await indexer.refresh(now: start.addingTimeInterval(1)).sessions.isEmpty)
        let later = start.addingTimeInterval(SessionIndexer.staleRecheckInterval + 1)
        #expect(await indexer.refresh(now: later).sessions.map(\.summary.title) == ["Resumed task"])
    }
}
