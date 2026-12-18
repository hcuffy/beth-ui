import BethCore
import Foundation
import Testing

@testable import BethCore

struct SessionContentIndexTests {
    private func hits(_ query: String, _ index: SessionContentIndex, _ snapshots: [SessionSnapshot]) async -> Int {
        await index.search(query: query, in: snapshots).hits.count
    }

    @Test func appendedTextBecomesSearchableWithoutReadingOldBytes() async throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let snapshot = SessionSearchFixtures.snapshot(lines: SessionSearchFixtures.conversation, directory: directory)
        let index = SessionContentIndex()
        #expect(await hits("giraffe", index, [snapshot]) == 0)
        #expect(await index.scanCount == 1)
        try SessionSearchFixtures.append([SessionFixtures.assistant("A giraffe appeared.")], to: snapshot.session.path)
        #expect(await hits("giraffe", index, [snapshot]) == 1)
        #expect(await hits("zebra", index, [snapshot]) == 1)
        #expect(await index.scanCount == 2)
    }

    @Test func unchangedFileIsNotReadAgain() async {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let snapshot = SessionSearchFixtures.snapshot(lines: SessionSearchFixtures.conversation, directory: directory)
        let index = SessionContentIndex()
        _ = await hits("zebra", index, [snapshot])
        _ = await hits("unicorn", index, [snapshot])
        _ = await hits("build", index, [snapshot])
        #expect(await index.scanCount == 1)
    }

    @Test func replacedFileIsParsedFromTheStart() async throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let snapshot = SessionSearchFixtures.snapshot(lines: SessionSearchFixtures.conversation, directory: directory)
        let index = SessionContentIndex()
        #expect(await hits("zebra", index, [snapshot]) == 1)
        try FileManager.default.removeItem(atPath: snapshot.session.path)
        SessionSearchFixtures.write(
            [SessionFixtures.user("Fix the build"), SessionFixtures.assistant("Only a walrus here.")], to: snapshot.session.path)
        #expect(await hits("zebra", index, [snapshot]) == 0)
        #expect(await hits("walrus", index, [snapshot]) == 1)
    }

    @Test func truncatedFileIsParsedFromTheStart() async throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let snapshot = SessionSearchFixtures.snapshot(lines: SessionSearchFixtures.conversation, directory: directory)
        let index = SessionContentIndex()
        #expect(await hits("zebra", index, [snapshot]) == 1)
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: snapshot.session.path))
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: Data((SessionFixtures.assistant("Only a walrus here.") + "\n").utf8))
        try handle.close()
        #expect(await hits("zebra", index, [snapshot]) == 0)
        #expect(await hits("walrus", index, [snapshot]) == 1)
    }

    @Test func sessionsLeavingTheListAreDropped() async {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let first = SessionSearchFixtures.snapshot(id: SessionFixtures.firstId, lines: SessionSearchFixtures.conversation, directory: directory)
        let second = SessionSearchFixtures.snapshot(id: SessionFixtures.secondId, lines: SessionSearchFixtures.conversation, directory: directory)
        let index = SessionContentIndex()
        #expect(await hits("zebra", index, [first, second]) == 2)
        #expect(await index.indexedFileCount == 2)
        #expect(await hits("zebra", index, [first]) == 1)
        #expect(await index.indexedFileCount == 1)
    }

    @Test func missingFileIsNotAMatch() async {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let snapshot = SessionSearchFixtures.snapshot(lines: SessionSearchFixtures.conversation, directory: directory)
        try? FileManager.default.removeItem(atPath: snapshot.session.path)
        #expect(await hits("zebra", SessionContentIndex(), [snapshot]) == 0)
        #expect(await hits("build", SessionContentIndex(), [snapshot]) == 1)
    }

    @Test func conversationReaderListsTheSameMessagesAsTheIndex() async throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let snapshot = SessionSearchFixtures.snapshot(lines: SessionSearchFixtures.conversation, directory: directory)
        let messages = try #require(TranscriptConversationReader.read(path: snapshot.session.path))
        #expect(messages.map(\.role) == [.user, .assistant, .user, .assistant])
        let hit = try #require(await SessionContentIndex().search(query: "unicorn", in: [snapshot]).hits.first)
        #expect(hit.location == .conversation(messageIndex: 3, role: .assistant))
        #expect(messages[3].text.contains("unicorn"))
    }
}
