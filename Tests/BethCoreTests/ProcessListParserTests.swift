import Foundation
import Testing

@testable import BethCore

struct ProcessListParserTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private let psOutput = """
          101    05:30 /usr/local/bin/claude --model x
          102 01:02:03 claude --resume \(SessionFixtures.firstId)
          103 2-00:00:10 node /opt/lib/node_modules/@anthropic-ai/claude-code/cli.js
          104    00:05 claude --resume \(SessionFixtures.secondId) --fork-session
          105    00:09 /bin/zsh -l
          106    00:09 vim claude-notes.txt
        """

    @Test func parsesElapsedTime() {
        #expect(ProcessListParser.parseElapsed("05:30") == 330)
        #expect(ProcessListParser.parseElapsed("01:02:03") == 3723)
        #expect(ProcessListParser.parseElapsed("2-00:00:10") == 172_810)
        #expect(ProcessListParser.parseElapsed("junk") == nil)
    }

    @Test func parsesClaudeProcessesOnly() {
        let processes = ProcessListParser.parseProcesses(psOutput, now: now)
        #expect(processes.map(\.pid) == [101, 102, 103, 104])
        #expect(processes[0].startedAt == now.addingTimeInterval(-330))
        #expect(processes[1].resumedSessionId == SessionFixtures.firstId)
        #expect(!processes[1].isFork)
        #expect(processes[3].isFork)
    }

    @Test func parsesLsofAndEnvironment() {
        let lsof = "p101\nn/work/alpha\np102\nn/work/beta gamma\n"
        #expect(ProcessListParser.parseWorkingDirectories(lsof) == [101: "/work/alpha", 102: "/work/beta gamma"])
        let env = "claude --x HOME=/home/u CLAUDE_CONFIG_DIR=/home/u/.claude-work/ TERM=xterm"
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: env) == "/home/u/.claude-work")
        #expect(ProcessListParser.parseConfigPath(fromEnvironmentOutput: "claude HOME=/x") == nil)
    }

    @Test func matcherClaimsNewestSessionsPerFolderAndConfig() {
        let older = SessionFixtures.session(id: SessionFixtures.firstId, modified: now.addingTimeInterval(-100))
        let newer = SessionFixtures.session(id: SessionFixtures.secondId, modified: now.addingTimeInterval(-10))
        let stale = SessionFixtures.session(id: SessionFixtures.thirdId, modified: now.addingTimeInterval(-9000))
        var process = ClaudeProcess(pid: 1, startedAt: now.addingTimeInterval(-500), resumedSessionId: nil, isFork: false)
        process.cwd = "/work/alpha"
        process.configPath = "/home/.claude"
        let ids = OpenSessionMatcher.openIds(processes: [process], sessions: [older, newer, stale])
        #expect(ids == [SessionFixtures.secondId])
        var second = process
        second.cwd = "/work/alpha"
        let both = OpenSessionMatcher.openIds(processes: [process, second], sessions: [older, newer, stale])
        #expect(both == [SessionFixtures.firstId, SessionFixtures.secondId])
    }

    @Test func resumedProcessesNameTheirSessionAndForksDoNot() {
        let resumed = ClaudeProcess(pid: 1, startedAt: now, resumedSessionId: SessionFixtures.firstId, isFork: false)
        let fork = ClaudeProcess(pid: 2, startedAt: now, resumedSessionId: SessionFixtures.secondId, isFork: true)
        let ids = OpenSessionMatcher.openIds(processes: [resumed, fork], sessions: [])
        #expect(ids == [SessionFixtures.firstId])
    }

    @Test func detectorRunsPsLsofAndEnvironmentThroughRunner() async {
        let runner = FakeCommandRunner { request in
            switch request.executable {
            case "/usr/sbin/lsof": CommandResult(standardOutput: "p101\nn/work/alpha\n")
            case "/bin/ps" where request.arguments.first == "eww": CommandResult(standardOutput: "claude CLAUDE_CONFIG_DIR=/home/.claude-work")
            default: CommandResult(standardOutput: "  101 05:30 claude\n")
            }
        }
        let detector = OpenSessionDetector(runner: runner, defaultConfigPath: "/home/.claude")
        let processes = await detector.detectProcesses(now: now)
        #expect(processes?.first?.cwd == "/work/alpha")
        #expect(processes?.first?.configPath == "/home/.claude-work")
    }
}
