import Foundation
import Testing

@testable import BethCore

struct SessionResumeTests {
    private let work = ConfigDirectory(path: "/home/.claude-work", label: "work", isDefault: false)
    private let plain = ConfigDirectory(path: "/home/.claude", label: "default", isDefault: true)

    private func session(id: String = SessionFixtures.firstId, config: ConfigDirectory, cwd: String) -> IndexedSession {
        var summary = TranscriptSummary()
        summary.cwd = cwd
        return IndexedSession(id: id, config: config, path: "/x", modified: Date(), summary: summary)
    }

    @Test func buildsResumeAndForkLaunchWithArgumentsNotInterpolation() throws {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let item = session(config: work, cwd: directory)
        let resume = try SessionResume.tabRequest(SessionResumeRequest(session: item, knownConfigs: [work, plain], isFork: false))
        #expect(resume.launchCommand?.script == SessionResume.resumeScript)
        #expect(resume.launchCommand?.arguments == [SessionFixtures.firstId])
        #expect(resume.workingDirectory == directory)
        #expect(resume.environment == ["CLAUDE_CONFIG_DIR": "/home/.claude-work"])
        let fork = try SessionResume.tabRequest(SessionResumeRequest(session: item, knownConfigs: [work], isFork: true))
        #expect(fork.launchCommand?.script.contains("--fork-session") == true)
    }

    @Test func defaultConfigNeedsNoEnvironmentAndMissingFolderFallsBackToHome() throws {
        let request = try SessionResume.tabRequest(
            SessionResumeRequest(session: session(config: plain, cwd: "/definitely/missing"), knownConfigs: [plain], isFork: false),
            homeDirectory: "/home/user")
        #expect(request.environment.isEmpty)
        #expect(request.workingDirectory == "/home/user")
    }

    @Test func rejectsBadIdsAndUnknownConfigs() {
        let badId = session(id: "x; rm -rf /", config: plain, cwd: "/tmp")
        #expect(throws: SessionResumeError.invalidSessionId) {
            try SessionResume.tabRequest(SessionResumeRequest(session: badId, knownConfigs: [plain], isFork: false))
        }
        #expect(throws: SessionResumeError.unknownConfigDirectory) {
            try SessionResume.tabRequest(SessionResumeRequest(session: session(config: work, cwd: "/tmp"), knownConfigs: [plain], isFork: false))
        }
    }

    @Test func tabKeepsEnvironment() async {
        let store = await TerminalSessionStore(userDefaults: UserDefaults(suiteName: UUID().uuidString) ?? .standard)
        let identifier = await store.openTab(TerminalTabRequest(workingDirectory: "/tmp", environment: ["A": "B"]))
        #expect(await store.tabs.first { $0.id == identifier }?.environment == ["A": "B"])
    }
}
