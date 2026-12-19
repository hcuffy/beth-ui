import Foundation
import Testing

@testable import BethCore

struct InsightSessionLimitsTests {
    private func collect(
        _ home: InsightFixtureHome, limits: InsightSessionLimits = InsightSessionLimits(), fileSystem: any InsightFileSystem = RealInsightFileSystem()
    ) async -> InsightSourceOutput {
        let source = InsightSessionsSource(
            locations: InsightSessionLocations(claudeFolders: { [home.path + "/.claude"] }, homeDirectory: home.path), limits: limits)
        let context = InsightScanContext(request: makeInsightRequest(), fileSystem: InsightGuardedFileSystem(base: fileSystem), now: home.now)
        return await source.collect(context: context)
    }

    private func addCursorSessions(_ home: InsightFixtureHome, count: Int) throws {
        for index in 0..<count {
            try home.addCursorSession(
                CursorSessionFixture(
                    id: "cursor-\(index)", prompts: ["Question number \(index) about the build"], modified: home.hoursAgo(Double(index + 1))))
        }
    }

    @Test func defaultLimitsAreDocumented() {
        let limits = InsightSessionLimits()
        #expect(limits.maximumFiles == 2000)
        #expect(limits.maximumTotalBytes == 256 * 1024 * 1024)
    }

    @Test func fileCapKeepsTheNewestFiles() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addCursorSessions(home, count: 6)
        var limits = InsightSessionLimits()
        limits.maximumFiles = 3
        let sessions = await collect(home, limits: limits).sessions ?? []
        #expect(sessions.map(\.id).sorted() == ["cursor-cursor-0", "cursor-cursor-1", "cursor-cursor-2"])
    }

    @Test func byteCapIsCheckedBeforeEachRead() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addCursorSessions(home, count: 4)
        let recorder = RecordingInsightFileSystem()
        let fileSize = try #require(
            RealInsightFileSystem().fileSize(at: home.path + "/.cursor/projects/Users-example-app/agent-transcripts/cursor-0/cursor-0.jsonl"))
        var limits = InsightSessionLimits()
        limits.maximumTotalBytes = fileSize * 2 + fileSize / 2
        let sessions = await collect(home, limits: limits, fileSystem: recorder).sessions ?? []
        #expect(sessions.count == 2)
        #expect(recorder.calls.filter { $0.hasPrefix("read:") }.count == 2)
    }

    @Test func oversizedFileIsSkippedWithoutReadingItAndSmallerOnesStillRead() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addCursorSession(CursorSessionFixture(id: "big", prompts: [String(repeating: "word ", count: 300)], modified: home.hoursAgo(1)))
        try home.addCursorSession(CursorSessionFixture(id: "small", prompts: ["Tiny question here"], modified: home.hoursAgo(2)))
        let recorder = RecordingInsightFileSystem()
        var limits = InsightSessionLimits()
        limits.maximumTotalBytes = 400
        let sessions = await collect(home, limits: limits, fileSystem: recorder).sessions ?? []
        #expect(sessions.map(\.id) == ["cursor-small"])
        #expect(!recorder.calls.contains { $0.hasPrefix("read:") && $0.contains("/big/") })
    }

    @Test func malformedLinesAreSkippedInEveryFormat() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        let broken = ["{not json", "[1,2,3]", "{\"type\":\"user\"}", ""]
        try home.addSession(id: "claude-bad", lines: broken + [InsightLine.prompt("A valid Claude question here", at: home.hoursAgo(2))])
        try home.addCodexSession(lines: broken + [CodexLine.prompt("A valid Codex question here", at: home.hoursAgo(2))])
        let cursorDirectory = home.path + "/.cursor/projects/Users-example-app/agent-transcripts/cursor-bad"
        try FileManager.default.createDirectory(atPath: cursorDirectory, withIntermediateDirectories: true)
        let cursorLines =
            broken + [InsightLine.json(["role": "user", "message": ["content": [["type": "text", "text": "A valid Cursor question here"]]]])]
        try cursorLines.joined(separator: "\n").write(toFile: cursorDirectory + "/cursor-bad.jsonl", atomically: true, encoding: .utf8)
        let sessions = await collect(home).sessions ?? []
        #expect(Set(sessions.map(\.tool)) == [.claudeCode, .codex, .cursor])
        #expect(sessions.allSatisfy { $0.events.count == 1 })
    }

    @Test func emptyToolFoldersGiveNoSessionsAndNoNotes() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        for folder in [".claude/projects", ".cursor/projects", ".codex/sessions/2026/12/05", ".t3/userdata"] {
            try FileManager.default.createDirectory(atPath: home.path + "/" + folder, withIntermediateDirectories: true)
        }
        let output = await collect(home)
        #expect(output.sessions?.isEmpty == true)
        #expect(output.unreadableSources.isEmpty)
    }

    @Test func corruptT3DatabaseIsNamedAndOtherToolsStillRead() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try addCursorSessions(home, count: 1)
        try FileManager.default.createDirectory(atPath: home.path + "/.t3/userdata", withIntermediateDirectories: true)
        try String(repeating: "garbage ", count: 600).write(toFile: home.path + "/.t3/userdata/statev2.sqlite", atomically: true, encoding: .utf8)
        let output = await collect(home)
        #expect(output.unreadableSources == ["T3 Code (database not readable)"])
        #expect(output.sessions?.map(\.tool) == [.cursor])
    }

    @MainActor
    @Test func unreadableSourcesReachTheOverview() throws {
        let name = "beth.tests.limits.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: name))
        userDefaults.removePersistentDomain(forName: name)
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-limits-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        let store = InsightStore(
            settings: InsightsSettings(userDefaults: userDefaults), storage: InsightStorage(paths: paths), scanner: EmptyInsightScanner())
        store.turnOn()
        var result = InsightScanResult(insights: [], skippedProtectedCount: 0)
        result.unreadableSources = ["T3 Code (database busy)"]
        store.apply(result)
        #expect(store.overview().unreadableLine == "Could not read: T3 Code (database busy)")
        store.apply(InsightScanResult(insights: [], skippedProtectedCount: 0))
        #expect(store.overview().unreadableLine == nil)
    }
}
