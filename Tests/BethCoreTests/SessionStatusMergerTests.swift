import Foundation
import Testing

@testable import BethCore

struct SessionStatusMergerTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func merge(
        sessions: [IndexedSession], hooks: [HookEvent] = [], agents: [HerdrAgent] = [], openIds: Set<String>? = []
    ) -> [String: SessionSnapshot] {
        var table = HookStateTable()
        table.apply(hooks)
        let input = SessionMergeInput(sessions: sessions, hooks: table, herdrAgents: agents, openIds: openIds, now: now)
        return Dictionary(uniqueKeysWithValues: SessionStatusMerger.merge(input).map { ($0.id, $0) })
    }

    private func hook(_ name: String, secondsAgo: Double, kind: String = "") -> HookEvent {
        HookEvent(date: now.addingTimeInterval(-secondsAgo), name: name, sessionId: SessionFixtures.firstId, notificationType: kind)
    }

    private func agent(_ status: AgentStatus, cwd: String = "/work/alpha") -> HerdrAgent {
        HerdrAgent(agent: "claude", status: status, cwd: cwd, paneId: "w1:p1", title: "")
    }

    @Test func sessionWithoutAnySignalIsNotLive() {
        let result = merge(sessions: [SessionFixtures.session(modified: now.addingTimeInterval(-5))])
        #expect(result[SessionFixtures.firstId]?.isLive == false)
        #expect(result[SessionFixtures.firstId]?.status == .idle)
    }

    @Test func hookStatusWinsOverHerdrAndHeuristic() {
        let session = SessionFixtures.session(modified: now.addingTimeInterval(-30), activity: .assistantReply)
        let result = merge(
            sessions: [session], hooks: [hook("Notification", secondsAgo: 28, kind: "permission_prompt")], agents: [agent(.working)],
            openIds: [session.id])
        #expect(result[session.id]?.status == .needsPermission)
    }

    @Test func staleHookFallsBackToHerdrThenHeuristic() {
        let session = SessionFixtures.session(modified: now.addingTimeInterval(-2), activity: .toolResult)
        let stale = [hook("Stop", secondsAgo: 60)]
        #expect(merge(sessions: [session], hooks: stale, agents: [agent(.needsPermission)])[session.id]?.status == .needsPermission)
        #expect(merge(sessions: [session], hooks: stale, openIds: [session.id])[session.id]?.status == .working)
    }

    @Test func heuristicUsesLastActivity() {
        let reply = SessionFixtures.session(modified: now.addingTimeInterval(-60), activity: .assistantReply)
        let tool = SessionFixtures.session(id: SessionFixtures.secondId, modified: now.addingTimeInterval(-60), activity: .toolPending)
        let result = merge(sessions: [reply, tool], openIds: [reply.id, tool.id])
        #expect(result[reply.id]?.status == .waitingForReply)
        #expect(result[tool.id]?.status == .idle)
    }

    @Test func sessionEndRemovesSessionFromLiveList() {
        let session = SessionFixtures.session(modified: now.addingTimeInterval(-160))
        let result = merge(sessions: [session], hooks: [hook("Stop", secondsAgo: 200), hook("SessionEnd", secondsAgo: 150)], openIds: [session.id])
        #expect(result[session.id]?.isLive == false)
        let resumed = merge(
            sessions: [SessionFixtures.session(modified: now.addingTimeInterval(-10))], hooks: [hook("SessionEnd", secondsAgo: 150)], openIds: [])
        #expect(resumed[SessionFixtures.firstId]?.isLive == false)
        let reopened = merge(sessions: [session], hooks: [hook("SessionEnd", secondsAgo: 150), hook("SessionStart", secondsAgo: 100)], openIds: [])
        #expect(reopened[session.id]?.isLive == true)
    }

    @Test func hookLivenessExpiresWhenProcessScanSeesNothing() {
        let session = SessionFixtures.session(modified: now.addingTimeInterval(-500))
        let old = [hook("Stop", secondsAgo: 500)]
        #expect(merge(sessions: [session], hooks: old, openIds: [])[session.id]?.isLive == false)
        #expect(merge(sessions: [session], hooks: old, openIds: nil)[session.id]?.isLive == true)
        #expect(merge(sessions: [session], hooks: [hook("Stop", secondsAgo: 30)], openIds: [])[session.id]?.isLive == true)
    }

    @Test func herdrAgentMatchesNewestOpenSessionWithSameFolder() {
        let older = SessionFixtures.session(id: SessionFixtures.firstId, modified: now.addingTimeInterval(-500))
        let newer = SessionFixtures.session(id: SessionFixtures.secondId, modified: now.addingTimeInterval(-300))
        let other = SessionFixtures.session(id: SessionFixtures.thirdId, cwd: "/work/beta", modified: now)
        let result = merge(sessions: [older, newer, other], agents: [agent(.doneUnseen)])
        #expect(result[newer.id]?.paneId == "w1:p1")
        #expect(result[newer.id]?.status == .doneUnseen)
        #expect(result[newer.id]?.isLive == true)
        #expect(result[older.id]?.paneId == nil)
        #expect(result[other.id]?.isLive == false)
        let preferOpen = merge(sessions: [older, newer], agents: [agent(.idle)], openIds: [older.id])
        #expect(preferOpen[older.id]?.paneId == "w1:p1")
    }
}
