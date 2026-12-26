import Foundation
import Testing

@testable import BethCore

struct SessionPaneAmbiguityTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private var older: IndexedSession { SessionFixtures.session(id: SessionFixtures.firstId, modified: now.addingTimeInterval(-500)) }
    private var newer: IndexedSession { SessionFixtures.session(id: SessionFixtures.secondId, modified: now.addingTimeInterval(-300)) }

    private func agent(_ pane: String) -> HerdrAgent {
        HerdrAgent(agent: "claude", status: .needsPermission, cwd: "/work/alpha", paneId: pane, title: "")
    }

    private func merge(agents: [HerdrAgent], openIds: Set<String>?) -> [String: SessionSnapshot] {
        let input = SessionMergeInput(sessions: [older, newer], hooks: HookStateTable(), herdrAgents: agents, openIds: openIds, now: now)
        return Dictionary(uniqueKeysWithValues: SessionStatusMerger.merge(input).map { ($0.id, $0) })
    }

    @Test func oneAgentAndOneOpenSessionArePaired() {
        let result = merge(agents: [agent("w1:p1")], openIds: [older.id])
        #expect(result[older.id]?.paneId == "w1:p1")
        #expect(result[older.id]?.isPaneAmbiguous == false)
        #expect(result[newer.id]?.paneId == nil)
        #expect(PanePolicy.replyRefusal(for: result[older.id], paneId: "w1:p1") == nil)
    }

    @Test(arguments: [["w1:p1", "w1:p2"], ["w1:p2", "w1:p1"]])
    func twoAgentsInOneFolderAreNeverPairedByListOrder(panes: [String]) {
        let result = merge(agents: panes.map(agent), openIds: [older.id, newer.id])
        for id in [older.id, newer.id] {
            #expect(result[id]?.paneId == nil)
            #expect(result[id]?.isPaneAmbiguous == true)
            #expect(result[id]?.isLive == true)
            #expect(result[id]?.status != .needsPermission)
            #expect(PanePolicy.replyRefusal(for: result[id], paneId: "w1:p1") == "\(PanePolicy.ambiguousMessage) Nothing was sent.")
        }
    }

    @Test func twoAgentsStayListedWithoutOtherOpenEvidence() {
        let result = merge(agents: [agent("w1:p1"), agent("w1:p2")], openIds: [])
        #expect(result.values.filter { $0.isLive && $0.isPaneAmbiguous && $0.paneId == nil }.count == 2)
    }

    @Test func oneAgentWithTwoOpenSessionsIsAmbiguous() {
        let result = merge(agents: [agent("w1:p1")], openIds: [older.id, newer.id])
        #expect(result.values.allSatisfy { $0.paneId == nil && $0.isPaneAmbiguous })
    }

    private func merge(hooks: [HookEvent], openIds: Set<String>?, processCounts: [String: Int] = [:]) -> [String: SessionSnapshot] {
        var table = HookStateTable()
        table.apply(hooks)
        var input = SessionMergeInput(sessions: [older, newer], hooks: table, herdrAgents: [agent("w1:p1")], openIds: openIds, now: now)
        input.processCounts = processCounts
        return Dictionary(uniqueKeysWithValues: SessionStatusMerger.merge(input).map { ($0.id, $0) })
    }

    private var crashedHook: HookEvent {
        HookEvent(date: now.addingTimeInterval(-3600), name: "Stop", sessionId: SessionFixtures.secondId, notificationType: "")
    }

    @Test func aStaleHookNeverTakesThePaneFromTheOpenSession() {
        let result = merge(hooks: [crashedHook], openIds: [older.id])
        #expect(result[older.id]?.paneId == "w1:p1")
        #expect(result[newer.id]?.paneId == nil)
        #expect(result[newer.id]?.isLive == false)
    }

    @Test func withoutAProcessScanAStaleHookAndARecentOneAreAmbiguous() {
        let recent = HookEvent(date: now.addingTimeInterval(-10), name: "Stop", sessionId: older.id, notificationType: "")
        let result = merge(hooks: [crashedHook, recent], openIds: nil)
        #expect(result.values.allSatisfy { $0.paneId == nil && $0.isPaneAmbiguous })
    }

    @Test func withoutAProcessScanASingleHookedSessionIsPaired() {
        let result = merge(hooks: [crashedHook], openIds: nil)
        #expect(result[newer.id]?.paneId == "w1:p1")
        #expect(result[older.id]?.paneId == nil)
    }

    @Test func aSecondProcessWithoutATranscriptMakesTheFolderAmbiguous() {
        let result = merge(hooks: [], openIds: [older.id], processCounts: ["/work/alpha": 2])
        #expect(result[older.id]?.paneId == nil)
        #expect(result[older.id]?.isPaneAmbiguous == true)
        #expect(merge(hooks: [], openIds: [older.id], processCounts: ["/work/alpha": 1])[older.id]?.paneId == "w1:p1")
    }

    @Test(arguments: [
        "claude -p hello", "/opt/homebrew/bin/claude --print", "claude mcp serve", "claude --model opus -p hi",
        "node /lib/@anthropic-ai/claude-code/cli.js mcp serve",
    ])
    func headlessCommandsAreRecognised(command: String) {
        #expect(ProcessListParser.isHeadlessCommand(command))
    }

    @Test(arguments: [
        "claude", "claude --resume \(SessionFixtures.firstId)", "claude mcp list", "claude explain the -p flag",
        "claude --allowedTools Bash(mkdir -p *)",
        "claude --append-system-prompt use -p for ports", "claude --dangerously-skip-permissions explain -p",
    ])
    func interactiveCommandsAreNotHeadless(command: String) {
        #expect(!ProcessListParser.isHeadlessCommand(command))
    }

    @Test func headlessProcessesAreNotCountedPerFolder() {
        let processes = ["claude", "claude mcp serve"].map { command in
            ClaudeProcess(pid: 1, startedAt: now, resumedSessionId: nil, isFork: false, cwd: "/work/alpha", arguments: command)
        }
        #expect(OpenSessionMatcher.interactiveCounts(processes) == ["/work/alpha": 1])
    }

    @Test func anMcpServerDoesNotOpenASecondSession() {
        let processes = ["claude", "claude mcp serve"].map { command in
            ClaudeProcess(
                pid: 1, startedAt: now.addingTimeInterval(-1000), resumedSessionId: nil, isFork: false, cwd: "/work/alpha",
                configPath: older.config.path, arguments: command)
        }
        #expect(OpenSessionMatcher.openIds(processes: processes, sessions: [older, newer]) == [newer.id])
    }

    @Test func aChangedOrMissingPaneIsRefused() {
        let result = merge(agents: [agent("w1:p1")], openIds: [newer.id])
        let moved = "\(PanePolicy.movedMessage) Nothing was sent."
        #expect(PanePolicy.replyRefusal(for: result[newer.id], paneId: "w1:p9") == moved)
        #expect(PanePolicy.replyRefusal(for: nil, paneId: "w1:p1") == moved)
    }
}
