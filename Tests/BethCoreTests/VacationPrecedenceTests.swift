import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationPrecedenceTests {
    @MainActor
    private struct Pair {
        let focus: FocusStoreFixture
        let vacation: VacationStoreFixture

        var posts: [SlackOutgoingMessage] { focus.client.posts }

        func cleanUp() {
            focus.cleanUp()
        }
    }

    private func makePair(supervisor: FeatureSupervisor? = nil) throws -> Pair {
        let focus = try FocusStoreFixture.make(supervision: FocusSupervision(supervisor: supervisor))
        focus.client.configure { $0.channels = [FocusFixtures.channel()] }
        let vacation = VacationStoreFixture.build(
            settings: focus.settings, client: FakeVacationSlack(direct: focus.client), clock: focus.clock,
            location: (focus.suite, focus.directory), supervision: FocusSupervision(supervisor: supervisor))
        return Pair(focus: focus, vacation: vacation)
    }

    @Test func bothOnSendsOnlyTheVacationReply() async throws {
        let pair = try makePair()
        defer { pair.cleanUp() }
        pair.focus.store.setEnabled(true)
        pair.vacation.store.setEnabled(true)
        pair.focus.incoming("1800000050.000100")
        await pair.vacation.store.poll()
        await pair.focus.store.poll()
        #expect(pair.posts.map(\.text) == ["I'm currently on vacation and away from Slack."])
        #expect(pair.focus.store.pendingEntries.isEmpty)
        #expect(pair.focus.store.isYieldingToVacation)
    }

    @Test func theOrderOfThePollsDoesNotMatter() async throws {
        let pair = try makePair()
        defer { pair.cleanUp() }
        pair.focus.store.setEnabled(true)
        pair.vacation.store.setEnabled(true)
        pair.focus.incoming("1800000050.000100")
        await pair.focus.store.poll()
        await pair.vacation.store.poll()
        await pair.focus.store.poll()
        #expect(pair.posts.count == 1)
        #expect(pair.posts.first?.text.contains("vacation") == true)
    }

    @Test func focusAloneStillAnswers() async throws {
        let pair = try makePair()
        defer { pair.cleanUp() }
        pair.focus.store.setEnabled(true)
        pair.focus.incoming("1800000050.000100")
        await pair.focus.store.poll()
        #expect(pair.posts.count == 1)
        #expect(pair.posts.first?.text.contains("focused") == true)
        #expect(!pair.focus.store.isYieldingToVacation)
    }

    @Test func focusDoesNotAnswerWhatArrivedDuringVacation() async throws {
        let pair = try makePair()
        defer { pair.cleanUp() }
        pair.focus.store.setEnabled(true)
        pair.vacation.store.setEnabled(true)
        pair.focus.clock.advance(by: 1000)
        pair.focus.incoming("1800000200.000100")
        await pair.vacation.store.poll()
        await pair.focus.store.poll()
        pair.focus.incoming("1800000300.000100")
        await pair.focus.store.poll()
        pair.vacation.store.setEnabled(false)
        await pair.focus.store.poll()
        #expect(pair.posts.count == 1)
        #expect(pair.focus.store.pendingEntries.isEmpty)
    }

    @Test func focusAnswersNewMessagesAfterVacationEnds() async throws {
        let pair = try makePair()
        defer { pair.cleanUp() }
        pair.focus.store.setEnabled(true)
        pair.vacation.store.setEnabled(true)
        await pair.focus.store.poll()
        pair.vacation.store.setEnabled(false)
        pair.focus.clock.advance(by: 2000)
        pair.focus.incoming("1800001500.000100")
        await pair.focus.store.poll()
        #expect(pair.posts.count == 1)
        #expect(pair.posts.first?.text.contains("focused") == true)
    }

    @Test func focusAnswersAgainWhenVacationExpires() async throws {
        let pair = try makePair()
        defer { pair.cleanUp() }
        pair.focus.settings.vacation.returnDay = VacationFixtures.returnDay(2)
        pair.focus.settings.vacation.returnDateEnabled = true
        pair.focus.store.setEnabled(true)
        pair.vacation.store.setEnabled(true)
        #expect(pair.focus.store.isYieldingToVacation)
        pair.focus.clock.advance(by: VacationFixtures.day(2).timeIntervalSince(pair.focus.clock.now))
        #expect(!pair.focus.store.isYieldingToVacation)
    }

    @Test func aPausedVacationDoesNotSilenceFocus() async throws {
        let supervisor = makeSupervisor()
        let pair = try makePair(supervisor: supervisor)
        defer { pair.cleanUp() }
        pair.focus.store.setEnabled(true)
        pair.vacation.store.setEnabled(true)
        supervisor.pause(.vacation, reason: .user)
        pair.focus.incoming("1800000050.000100")
        await pair.vacation.store.poll()
        await pair.focus.store.poll()
        #expect(pair.posts.count == 1)
        #expect(pair.posts.first?.text.contains("focused") == true)
    }
}
