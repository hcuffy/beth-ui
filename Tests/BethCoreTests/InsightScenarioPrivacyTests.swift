import Foundation
import Testing

@testable import BethCore

struct InsightScenarioPrivacyTests {
    private func collect(_ home: String, now: Date, fileSystem: any InsightFileSystem) async -> (sessions: [InsightParsedSession], skipped: Int) {
        let source = InsightSessionsSource(locations: InsightSessionLocations(claudeFolders: { [home + "/.claude"] }, homeDirectory: home))
        let guarded = InsightGuardedFileSystem(base: fileSystem)
        let context = InsightScanContext(request: makeInsightRequest(), fileSystem: guarded, now: now)
        let output = await source.collect(context: context)
        return (output.sessions ?? [], guarded.skippedProtectedCount)
    }

    @Test func protectedFoldersAreNeverOpenedInAnyTool() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addCursorSession(
            CursorSessionFixture(prompts: ["Hidden cursor prompt text"], modified: home.hoursAgo(1), project: "Users-example-secrets-app"))
        try home.addCodexSession(lines: [CodexLine.prompt("Hidden codex prompt text", at: home.hoursAgo(1))], day: "2026/12/credentials-day")
        try home.addCodexSession(lines: [CodexLine.prompt("Hidden second codex text", at: home.hoursAgo(1))], day: "2026/12/token-day")
        let claudeProjects = home.path + "/.claude/projects/-Users-example-secret-app"
        try FileManager.default.createDirectory(atPath: claudeProjects, withIntermediateDirectories: true)
        try InsightLine.prompt("Hidden claude prompt text", at: home.hoursAgo(1)).write(
            toFile: claudeProjects + "/one.jsonl", atomically: true, encoding: .utf8)
        let recorder = RecordingInsightFileSystem()
        let result = await collect(home.path, now: home.now, fileSystem: recorder)
        #expect(result.sessions.isEmpty)
        #expect(result.skipped >= 4)
        #expect(!recorder.calls.contains { $0.hasPrefix("read:") })
        let touched = recorder.calls.joined(separator: "\n")
        for name in ["secret", "credentials", "token"] { #expect(!touched.contains(name)) }
    }

    @Test func allowedFoldersAreReadAsControl() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addCursorSession(CursorSessionFixture(prompts: ["Visible cursor prompt text"], modified: home.hoursAgo(1)))
        let recorder = RecordingInsightFileSystem()
        let result = await collect(home.path, now: home.now, fileSystem: recorder)
        #expect(result.sessions.count == 1)
        #expect(recorder.calls.contains { $0.hasPrefix("read:") })
    }

    @Test func t3DatabaseInsideAProtectedFolderIsNotOpened() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        let protectedBase = home.path + "/token-home"
        let messages = [("thread", "Hidden T3 prompt text here", home.hoursAgo(1), "user")]
        try home.addT3Messages(messages, under: protectedBase)
        let blocked = await collect(protectedBase, now: home.now, fileSystem: RealInsightFileSystem())
        #expect(blocked.sessions.isEmpty)
        #expect(blocked.skipped > 0)
        try home.addT3Messages(messages)
        let allowed = await collect(home.path, now: home.now, fileSystem: RealInsightFileSystem())
        #expect(allowed.sessions.map(\.tool) == [.t3Code])
    }

    @Test func secretsNeverReachTitlesExamplesKeysOrTheStoredFile() async throws {
        let token = TestSecrets.githubToken
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let sessions = (0..<3).map { index in
            makeScenarioSession(
                id: "s-\(index)", tool: .t3Code, prompts: [("No, don't use \(token) in the config again", now - Double(index + 1) * 86_400)])
        }
        let analysis = InsightAnalyzer.analyze(makeScenarioInput(now: now, sessions: sessions))
        let insight = try #require(analysis.insights.first { $0.kind == .recurringCorrection })
        let visible = ([insight.title, insight.signalKey] + insight.evidence.examples).joined(separator: "\n")
        #expect(!visible.contains(token))
        #expect(visible.contains("config"))
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-scenario-privacy-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(atPath: paths.directory) }
        try InsightStorage(paths: paths).save(
            InsightDocument(version: InsightDocument.currentVersion, insights: [insight.sanitized()], skippedProtectedCount: 0))
        let stored = try String(contentsOfFile: paths.insights, encoding: .utf8)
        #expect(!stored.contains(token))
        #expect(!stored.contains("don't use"))
    }
}
