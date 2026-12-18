import BethCore
import Foundation
import Testing

@testable import BethCore

struct SessionStopPlannerTests {
    private func plan(
        _ session: IndexedSession, _ processes: [ClaudeProcess]?, among sessions: [IndexedSession]? = nil
    ) -> SessionStopPlan {
        SessionStopPlanner.plan(session: session, processes: processes, sessions: sessions ?? [session])
    }

    @Test func resumedProcessIsTiedByItsSessionId() {
        let session = StopFixtures.session()
        let process = StopFixtures.process(resumed: session.id)
        #expect(plan(session, [process, StopFixtures.process(pid: 200, resumed: SessionFixtures.secondId)]) == .process(process))
    }

    @Test func twoProcessesOnOneSessionAreAmbiguous() {
        let session = StopFixtures.session()
        let processes = [StopFixtures.process(resumed: session.id), StopFixtures.process(pid: 200, resumed: session.id)]
        #expect(plan(session, processes) == .unavailable(.ambiguousProcess))
    }

    @Test func singleProcessInTheFolderIsTiedToTheNewestSession() {
        let older = StopFixtures.session(id: SessionFixtures.firstId, modified: 2_000_050)
        let newer = StopFixtures.session(id: SessionFixtures.secondId, modified: 2_000_100)
        let process = StopFixtures.process()
        #expect(plan(newer, [process], among: [older, newer]) == .process(process))
        #expect(plan(older, [process], among: [older, newer]) == .unavailable(.processNotFound))
    }

    @Test func severalProcessesInOneFolderAreAmbiguous() {
        let session = StopFixtures.session()
        #expect(plan(session, [StopFixtures.process(), StopFixtures.process(pid: 200)]) == .unavailable(.ambiguousProcess))
    }

    @Test func processInAnotherFolderOrConfigDoesNotMatch() {
        let session = StopFixtures.session()
        #expect(plan(session, [StopFixtures.process(cwd: "/work/beta")]) == .unavailable(.processNotFound))
        #expect(plan(session, [StopFixtures.process(config: "/home/.claude-work")]) == .unavailable(.processNotFound))
    }

    @Test func processAlreadyClaimedByAnotherSessionDoesNotMatch() {
        let session = StopFixtures.session(id: SessionFixtures.firstId)
        let process = StopFixtures.process(resumed: SessionFixtures.secondId)
        #expect(plan(session, [process]) == .unavailable(.processNotFound))
    }

    @Test func noProcessAndNoProcessListAreRefused() {
        let session = StopFixtures.session()
        #expect(plan(session, []) == .unavailable(.processNotFound))
        #expect(plan(session, nil) == .unavailable(.processListUnavailable))
    }
}
