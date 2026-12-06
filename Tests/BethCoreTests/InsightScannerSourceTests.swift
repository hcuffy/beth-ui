import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct InsightScannerSourceTests {
    private func populate(_ home: InsightFixtureHome) throws {
        try home.addSkill(name: "release")
        try home.addSession(lines: [InsightLine.prompt("An ordinary question for the session", at: home.hoursAgo(1))])
    }

    @Test func sessionsOffMeansNoSessionFolderIsTouched() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try populate(home)
        let spy = RecordingInsightFileSystem()
        _ = await InsightScanner(homeDirectory: home.path, fileSystem: spy).scan(request: makeInsightRequest(sessions: false))
        #expect(!spy.calls.isEmpty)
        #expect(spy.calls.allSatisfy { !$0.contains("/projects") })
    }

    @Test func skillsOffMeansNoSkillFolderIsTouched() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try populate(home)
        let spy = RecordingInsightFileSystem()
        _ = await InsightScanner(homeDirectory: home.path, fileSystem: spy).scan(request: makeInsightRequest(skills: false))
        #expect(!spy.calls.isEmpty)
        #expect(spy.calls.allSatisfy { !$0.contains("/skills") })
    }

    @Test func bothOffMeansNoCalls() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try populate(home)
        let spy = RecordingInsightFileSystem()
        let result = await InsightScanner(homeDirectory: home.path, fileSystem: spy).scan(request: makeInsightRequest(sessions: false, skills: false))
        #expect(spy.calls.isEmpty)
        #expect(result.insights.isEmpty)
    }

    @Test func protectedSessionFoldersAreCountedAndNeverRead() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        let secretFolder = home.path + "/.claude/projects/-Users-example-secrets-app"
        try FileManager.default.createDirectory(atPath: secretFolder, withIntermediateDirectories: true)
        try "{}\n".write(toFile: secretFolder + "/one.jsonl", atomically: true, encoding: .utf8)
        let spy = RecordingInsightFileSystem()
        let result = await InsightScanner(homeDirectory: home.path, fileSystem: spy).scan(request: makeInsightRequest())
        #expect(result.skippedProtectedCount >= 1)
        #expect(spy.calls.allSatisfy { !InsightPathPolicy.isProtected(path: String($0.drop { $0 != ":" }.dropFirst())) })
    }

    @Test func trackedKeysBelowThresholdStillGetOccurrences() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addSkill(name: "release")
        var lines: [String] = []
        for index in 1...2 {
            let at = home.hoursAgo(Double(index) * 30)
            lines.append(InsightLine.skillUse("release", at: at))
            lines.append(InsightLine.prompt("Wrong, do it differently", at: at + 60))
        }
        lines += (1...2).map {
            InsightLine.prompt("Please review the pull request and summarize the risks for ticket \($0)", at: home.hoursAgo(Double($0)))
        }
        try home.addSession(lines: lines)
        let tracked: Set<String> = [
            "corrected: release", "prompt: please review the pull request and summarize the risks for ticket", "failure: make check | lint",
        ]
        let result = await InsightScanner(homeDirectory: home.path).scan(request: makeInsightRequest(tracked: tracked))
        #expect(result.insights.isEmpty)
        #expect(result.occurrences["corrected: release"]?.count == 2)
        #expect(result.occurrences["prompt: please review the pull request and summarize the risks for ticket"]?.count == 2)
        #expect(result.occurrences["failure: make check | lint"] == [])
    }

    @Test func cancelledScanReadsNothing() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        for _ in 1...5 { try populate(home) }
        let spy = RecordingInsightFileSystem()
        let scanner = InsightScanner(homeDirectory: home.path, fileSystem: spy)
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            return await scanner.scan(request: makeInsightRequest())
        }
        task.cancel()
        _ = await task.value
        #expect(spy.calls.isEmpty)
    }

    @MainActor
    @Test func secretInPromptNeverReachesInsightsOrStoredFile() async throws {
        let home = InsightFixtureHome()
        let paths = BethSupportPaths(directory: NSTemporaryDirectory() + "beth-insight-secret-\(UUID().uuidString)")
        defer {
            home.remove()
            try? FileManager.default.removeItem(atPath: paths.directory)
        }
        let token = TestSecrets.githubToken
        let lines = (1...6).map {
            InsightLine.prompt("Deploy the staging build with \(token) and report the result of run \($0)", at: home.hoursAgo(Double($0)))
        }
        try home.addSession(lines: lines)
        let result = await InsightScanner(homeDirectory: home.path).scan(request: makeInsightRequest())
        #expect(result.insights.count == 1)
        for insight in result.insights {
            let text = ([insight.title, insight.signalKey] + insight.evidence.examples).joined(separator: "|")
            #expect(!text.contains(token))
        }
        #expect(!result.occurrences.keys.joined().contains(token))
        let name = "beth.tests.insights.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let store = InsightStore(
            settings: InsightsSettings(userDefaults: defaults), storage: InsightStorage(paths: paths),
            scanner: InsightScanner(homeDirectory: home.path))
        store.turnOn()
        await store.scanNow()
        #expect(store.insights.count == 1)
        let saved = try String(contentsOfFile: paths.insights, encoding: .utf8)
        #expect(!saved.contains(token))
        #expect(!saved.contains(String(token.dropFirst(8))))
        #expect(!saved.contains("occurrences"))
    }
}
