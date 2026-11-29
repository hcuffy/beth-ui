import Foundation
import Testing

@testable import BethCore

struct HookEventTests {
    private func event(_ name: String, kind: String = "", at seconds: Double = 100) -> HookEvent {
        HookEvent(date: Date(timeIntervalSince1970: seconds), name: name, sessionId: SessionFixtures.firstId, notificationType: kind)
    }

    @Test func parsesLineAndRejectsBadSessionIds() {
        let good = "1700000000\tStop\t\(SessionFixtures.firstId)\t\t/tmp/t.jsonl"
        #expect(HookEventParser.parse(line: good)?.name == "Stop")
        #expect(HookEventParser.parse(line: good)?.transcriptPath == "/tmp/t.jsonl")
        #expect(HookEventParser.parse(line: "1700000000\tStop\t../../etc\t\t") == nil)
        #expect(HookEventParser.parse(line: "abc\tStop\t\(SessionFixtures.firstId)") == nil)
        #expect(HookEventParser.parse(line: "garbage") == nil)
    }

    @Test func reducerMapsEventsToStatus() {
        var table = HookStateTable()
        table.apply(event("SessionStart"))
        #expect(table[SessionFixtures.firstId]?.status == .idle)
        table.apply(event("UserPromptSubmit", at: 101))
        #expect(table[SessionFixtures.firstId]?.status == .working)
        table.apply(event("Notification", kind: "permission_prompt", at: 102))
        #expect(table[SessionFixtures.firstId]?.status == .needsPermission)
        table.apply(event("PostToolUse", at: 103))
        #expect(table[SessionFixtures.firstId]?.status == .working)
        table.apply(event("Notification", kind: "idle_prompt", at: 104))
        #expect(table[SessionFixtures.firstId]?.status == .waitingForReply)
        table.apply(event("Stop", at: 105))
        #expect(table[SessionFixtures.firstId]?.status == .waitingForReply)
        table.apply(event("Notification", kind: "auth_success", at: 106))
        #expect(table[SessionFixtures.firstId]?.status == .waitingForReply)
        table.apply(event("PreToolUse", at: 107))
        #expect(table[SessionFixtures.firstId]?.date == Date(timeIntervalSince1970: 105))
        table.apply(event("SessionEnd", at: 108))
        #expect(table[SessionFixtures.firstId]?.isClosed == true)
        table.apply(event("SessionStart", at: 109))
        #expect(table[SessionFixtures.firstId]?.isClosed == false)
    }

    @Test func readerReadsOnlyNewBytesAndRotates() async throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let paths = BethSupportPaths(directory: directory)
        let reader = HookEventReader(paths: paths)
        #expect(await reader.readNewEvents().isEmpty)
        let first = "1\tSessionStart\t\(SessionFixtures.firstId)\t\t\n"
        FileManager.default.createFile(atPath: paths.events, contents: Data(first.utf8))
        #expect(await reader.readNewEvents().count == 1)
        #expect(await reader.readNewEvents().isEmpty)
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: paths.events))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("2\tStop\t\(SessionFixtures.firstId)\t\t\n3\tSto".utf8))
        try handle.close()
        let events = await reader.readNewEvents()
        #expect(events.map(\.name) == ["Stop"])
        let padding = String(repeating: "x", count: Int(HookEventReader.rotationThreshold))
        let big = try FileHandle(forWritingTo: URL(fileURLWithPath: paths.events))
        try big.seekToEnd()
        try big.write(contentsOf: Data("p\n\(padding)\n".utf8))
        try big.close()
        _ = await reader.readNewEvents()
        #expect(FileManager.default.fileExists(atPath: paths.rotatedEvents))
        #expect(!FileManager.default.fileExists(atPath: paths.events))
    }
}
