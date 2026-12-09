import Foundation
import Testing

@testable import BethCore

struct ProcessConfigPathSecurityTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let title = "claude Fix x CLAUDE_CONFIG_DIR=/Users/example/evil"

    @Test func aVariableInsideTheArgumentsIsIgnoredWhenArgumentsAreKnown() {
        let output = title + " HOME=/Users/example TERM=xterm"
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: output, arguments: title) == nil)
        let real = title + " HOME=/Users/example CLAUDE_CONFIG_DIR=/Users/example/.claude-work TERM=xterm"
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: real, arguments: title) == "/Users/example/.claude-work")
    }

    @Test func theLastVariableWinsWhenArgumentsAreUnknown() {
        let real = title + " HOME=/Users/example CLAUDE_CONFIG_DIR=/Users/example/.claude-work TERM=xterm"
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: real) == "/Users/example/.claude-work")
    }

    @Test func detectorStripsTheArgumentsBeforeLookingForTheVariable() async {
        let runner = FakeCommandRunner { request in
            switch request.executable {
            case "/usr/sbin/lsof": CommandResult(standardOutput: "p101\nn/work/alpha\n")
            case "/bin/ps" where request.arguments.first == "eww": CommandResult(standardOutput: self.title + " HOME=/Users/example TERM=x")
            default: CommandResult(standardOutput: "  101 05:30 \(self.title)\n")
            }
        }
        let detector = OpenSessionDetector(runner: runner, defaultConfigPath: "/Users/example/.claude")
        let processes = await detector.detectProcesses(now: now)
        #expect(processes?.first?.configPath == "/Users/example/.claude")
    }

    @Test func processDerivedFoldersAreListedReadOnlyAndNamedOnesAreNot() throws {
        let fixture = try PluginFixtureHome()
        try fixture.write("{}", to: ".claude-work/settings.json")
        try fixture.write("{}", to: "evil/settings.json")
        try fixture.write("{}", to: "mine/settings.json")
        let discovery = SessionDiscovery(homeDirectory: fixture.home, environment: ["CLAUDE_CONFIG_DIR": fixture.home + "/mine"])
        let running = [fixture.home + "/evil", fixture.home + "/mine", fixture.home + "/.claude-work"]
        let configs = discovery.configDirectories(runningConfigPaths: running)
        let flags = Dictionary(uniqueKeysWithValues: configs.map { (($0.path as NSString).lastPathComponent, $0.isReadOnly) })
        #expect(flags == [".claude-work": false, "mine": false, "evil": true])
    }

    @Test func resumeAndHooksRefuseAProcessDerivedFolder() throws {
        let fixture = try PluginFixtureHome()
        try fixture.write("{}", to: "evil/settings.json")
        let evil = try #require(
            SessionDiscovery(homeDirectory: fixture.home, environment: [:]).configDirectories(runningConfigPaths: [fixture.home + "/evil"]).first)
        #expect(evil.isReadOnly)
        var summary = TranscriptSummary()
        summary.cwd = fixture.home
        let session = IndexedSession(id: SessionFixtures.firstId, config: evil, path: "/x", modified: Date(), summary: summary)
        #expect(throws: SessionResumeError.readOnlyConfigDirectory) {
            try SessionResume.tabRequest(SessionResumeRequest(session: session, knownConfigs: [evil], isFork: false))
        }
        let installer = HooksInstaller(command: "\"/tmp/Beth/hook.sh\"", homeDirectory: fixture.home)
        #expect(throws: HooksInstallerError.self) { try installer.preview(.install, for: evil) }
        #expect(FileManager.default.contents(atPath: evil.settingsPath) == Data("{}".utf8))
    }

    @Test func aReadOnlyCopyOfAKnownPathIsNotKnown() {
        let trusted = ConfigDirectory(path: "/Users/example/.claude-work", label: "work", isDefault: false)
        var observed = trusted
        observed.isReadOnly = true
        #expect(observed != trusted)
    }
}
