import BethCore
import Foundation
import Testing

@testable import BethCore

struct SessionStopStaysClosedTests {
    private func event(_ name: String, at seconds: TimeInterval, kind: String = "") -> HookEvent {
        HookEvent(date: Date(timeIntervalSince1970: seconds), name: name, sessionId: SessionFixtures.firstId, notificationType: kind)
    }

    private func closedTable(at seconds: TimeInterval = 100) -> HookStateTable {
        var table = HookStateTable()
        table.apply(event("PostToolUse", at: 90))
        table.markClosed(sessionId: SessionFixtures.firstId, at: Date(timeIntervalSince1970: seconds))
        return table
    }

    @Test func earlierOrEqualEventsDoNotReopenAClosedSession() {
        for name in ["Stop", "PostToolUse", "UserPromptSubmit", "SessionStart"] {
            for seconds in [95.0, 100.0] {
                var table = closedTable()
                table.apply(event(name, at: seconds))
                #expect(table[SessionFixtures.firstId]?.isClosed == true, "\(name) at \(seconds)")
            }
        }
    }

    @Test func laterNonStartEventsDoNotReopenAClosedSession() {
        var table = closedTable()
        table.apply(event("PostToolUse", at: 150))
        table.apply(event("Stop", at: 151))
        table.apply(event("Notification", at: 152, kind: "permission_prompt"))
        #expect(table[SessionFixtures.firstId]?.isClosed == true)
    }

    @Test func newerSessionStartReopens() {
        var table = closedTable()
        table.apply(event("SessionStart", at: 101))
        #expect(table[SessionFixtures.firstId]?.isClosed == false)
    }

    @Test func closedSessionStaysNotLiveWithAnOpenHerdrPane() {
        var table = closedTable()
        table.apply([event("Stop", at: 99), event("PostToolUse", at: 100), event("Notification", at: 100, kind: "permission_prompt")])
        let session = SessionFixtures.session(modified: Date(timeIntervalSince1970: 98))
        let agent = HerdrAgent(agent: "claude", status: .working, cwd: "/work/alpha", paneId: "w1:p1", title: "")
        let input = SessionMergeInput(
            sessions: [session], hooks: table, herdrAgents: [agent], openIds: [session.id], now: Date(timeIntervalSince1970: 101))
        #expect(SessionStatusMerger.merge(input).first?.isLive == false)
    }
}
