import Foundation
import Testing

@testable import BethCore

@MainActor
struct HonestSetupMessageTests {
    private func makeSettings() throws -> AppSettings {
        let suiteName = "io.github.hcuffy.beth.tests.honest-\(UUID().uuidString)"
        return AppSettings(userDefaults: try #require(UserDefaults(suiteName: suiteName)))
    }

    @Test func insecureBaseUrlIsRejectedAtSave() throws {
        let settings = try makeSettings()
        let problem = settings.saveBaseUrl("http://github.example.com", for: .github)
        #expect(problem?.contains("https://") == true)
        #expect(settings.githubBaseUrl == AppSettings.defaultGithubBaseUrl)
        #expect(settings.saveBaseUrl("https://git.example.com", for: .gitlab) == nil)
        #expect(settings.gitlabBaseUrl == "https://git.example.com")
    }

    @Test func storedInsecureBaseUrlReportsTheUrlInsteadOfNotSetUp() async throws {
        let settings = try makeSettings()
        settings.githubBaseUrl = "http://github.example.com"
        let secrets = InMemorySecretStore()
        try secrets.saveToken("test-token", for: .github)
        let client = try #require(TaskClientFactory(secrets: secrets, settings: settings).client(for: .github))
        await #expect(throws: TaskClientError.invalidBaseUrl) { try await client.fetchAssigned() }
    }
}

struct HonestTaskStatusTests {
    private func status(_ states: [TaskSource: TaskSourceState], hasRefreshed: Bool = true, health: FeatureHealth = .running) -> TaskListStatus {
        TaskListStatus(sourceStates: states, hasRefreshed: hasRefreshed, health: health)
    }

    @Test func emptyMessageMatchesTheState() {
        #expect(status([.github: .loaded(count: 0)]).emptyMessage == "No tasks")
        #expect(status([.github: .failed(message: "Offline.")]).emptyMessage == "GitHub: Offline.")
        #expect(status([.github: .notConfigured]).emptyMessage.hasPrefix("Connect GitHub"))
        #expect(status([:], hasRefreshed: false).emptyMessage == "Loading tasks")
        #expect(status([:], health: .paused(.safeMode)).emptyMessage == "Tasks: Paused by Safe Mode")
    }

    @Test func commandLineFailsWhenASourceIsUnreachable() {
        let response = HelperFormatter.taskResponse([], status: status([.github: .failed(message: "Offline.")]))
        #expect(!response.ok)
        #expect(response.error == "GitHub: Offline.")
        #expect(HelperFormatter.taskResponse([], status: status([.github: .loaded(count: 0)])) == .success(["No tasks."]))
    }
}

struct HonestFeatureMessageTests {
    @Test func slackShowsOneErrorState() {
        let faulted = SlackListPresentation(state: .failed(message: "Bad token."), isFaultShown: true, hasItems: false)
        #expect(!faulted.showsStatus && !faulted.showsHeadline && !faulted.showsEmptyState)
        let retrying = SlackListPresentation(state: .failed(message: "Offline."), isFaultShown: false, hasItems: false)
        #expect(retrying.showsStatus && !retrying.showsHeadline && !retrying.showsEmptyState)
        let healthy = SlackListPresentation(state: .loaded, isFaultShown: false, hasItems: false)
        #expect(healthy.showsStatus && healthy.showsHeadline && healthy.showsEmptyState)
    }

    @Test func diagnosticsDoesNotCallUnusedFeaturesRunning() {
        let facts = FeatureSetupFacts(services: .none)
        #expect(facts.statusText(of: .connector, health: .running) == "Off")
        #expect(facts.statusText(of: .voiceControl, health: .running) == "Off")
        #expect(facts.statusText(of: .slack, health: .running) == "Not set up")
        #expect(facts.statusText(of: .sessions, health: .running) == "Running")
        #expect(facts.statusText(of: .slack, health: .paused(.user)) == "Paused")
    }

    @Test func failedSourceLineShowsOnceWhenTheInboxIsEmpty() {
        let status = InboxStatus.sourcesFailed(count: 1)
        #expect(status.noticeLine(isListEmpty: true, filter: "") == nil)
        #expect(status.noticeLine(isListEmpty: false, filter: "") == "1 source failed to load")
        #expect(status.noticeLine(isListEmpty: true, filter: "zzz") == "1 source failed to load")
    }
}

struct HonestStorageMessageTests {
    @Test func corruptWidgetsFileIsReportedAsHidingWidgetsAndKept() throws {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = directory + "/mcp-widgets.json"
        try "not json".write(toFile: path, atomically: true, encoding: .utf8)
        let problem = #expect(throws: McpWidgetsStorageError.self) {
            try McpWidgetsStorage(paths: BethSupportPaths(directory: directory)).load()
        }
        #expect(problem?.message.contains("hidden") == true)
        #expect(InboxStorageNotices([nil, problem?.message]).lines.count == 1)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "not json")
    }

    @Test(arguments: ["garbage\u{0}bytes\n{broken\n", "\u{1}\u{2} no newline"])
    func corruptTranscriptIsUnreadableAndNotResumable(contents: String) throws {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = directory + "/\(SessionFixtures.firstId).jsonl"
        try contents.write(toFile: path, atomically: true, encoding: .utf8)
        let file = TranscriptFileInfo(path: path, inode: 1, size: UInt64(contents.utf8.count), modified: Date())
        let summary = try #require(TranscriptFileReader.advance(file, from: nil)).parser.summary
        #expect(summary.title == "(unreadable transcript)")
        let config = ConfigDirectory(path: directory, label: "test", isDefault: true)
        let session = IndexedSession(id: SessionFixtures.firstId, config: config, path: path, modified: Date(), summary: summary)
        #expect(throws: SessionResumeError.unreadableTranscript) {
            try SessionResume.tabRequest(SessionResumeRequest(session: session, knownConfigs: [config], isFork: false))
        }
    }

    @Test func readableTranscriptStaysResumable() {
        #expect(!SessionFixtures.parse([SessionFixtures.user("Hello")]).isUnreadable)
        #expect(!SessionFixtures.parse([#"{"type":"file-history-snapshot"}"#]).isUnreadable)
    }
}
