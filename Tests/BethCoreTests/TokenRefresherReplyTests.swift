import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class HeldSlackClient: SlackReading, Sendable {
    let calls = Mutex(0)
    let gate = AsyncStream.makeStream(of: Void.self)

    func snapshot() async throws(SlackError) -> SlackSnapshot {
        let number = calls.withLock { count in
            count += 1
            return count
        }
        if number == 1 {
            _ = await gate.stream.first { _ in true }
            throw .unauthorized
        }
        return TokenRefresherReplyTests.emptySnapshot
    }
}

@MainActor
@Suite struct TokenRefresherReplyTests {
    nonisolated static let emptySnapshot = SlackSnapshot(
        account: SlackAccount(userId: "U000ME", teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/"),
        conversations: [], mentions: [])

    private let sleeper = FakeSleeper()

    private func supervision(_ supervisor: FeatureSupervisor) -> FocusSupervision {
        let sleeper = sleeper
        return FocusSupervision(supervisor: supervisor, sleep: { try await sleeper.sleep($0) })
    }

    private func slackStore(_ client: any SlackReading, supervisor: FeatureSupervisor) -> SlackStore {
        var dependencies = SlackStoreDependencies(makeClient: { client })
        dependencies.supervisor = supervisor
        return SlackStore(dependencies: dependencies)
    }

    private func refresher(slack: SlackStore, focus: FocusStore, vacation: VacationStore) -> TokenRefresher {
        let tasks = TasksStore(dependencies: TasksStoreDependencies(makeClient: { _ in nil }))
        return TokenRefresher(targets: TokenRefreshTargets(tasks: tasks, slack: slack, focus: focus, vacation: vacation))
    }

    @Test func correctedSlackTokenConnectsTheFaultedSection() async throws {
        let supervisor = makeSupervisor()
        let focus = try FocusStoreFixture.make(supervision: supervision(supervisor))
        let vacation = try VacationStoreFixture.make(supervision: supervision(supervisor))
        defer {
            focus.cleanUp()
            vacation.cleanUp()
        }
        let client = ScriptedSlackClient(.failure(.unauthorized))
        let slack = slackStore(client, supervisor: supervisor)
        let refresher = refresher(slack: slack, focus: focus.store, vacation: vacation.store)
        await slack.refresh()
        #expect(supervisor.health(of: .slack).isFaulted)
        client.set(.success(Self.emptySnapshot))
        await refresher.tokenChanged(for: .slack)
        #expect(refresher.status(for: .slack) == .connected)
        #expect(supervisor.health(of: .slack) == .running)
    }

    @Test func aSlackRefreshAlreadyInFlightIsRunAgain() async throws {
        let supervisor = makeSupervisor()
        let focus = try FocusStoreFixture.make(supervision: supervision(supervisor))
        let vacation = try VacationStoreFixture.make(supervision: supervision(supervisor))
        defer {
            focus.cleanUp()
            vacation.cleanUp()
        }
        let client = HeldSlackClient()
        let slack = slackStore(client, supervisor: supervisor)
        let refresher = refresher(slack: slack, focus: focus.store, vacation: vacation.store)
        let earlier = Task { await slack.refresh() }
        #expect(await eventually { client.calls.withLock { $0 } == 1 })
        let saved = Task { await refresher.tokenChanged(for: .slack) }
        #expect(await eventually { !slack.refreshWaiters.isEmpty })
        client.gate.continuation.yield()
        await earlier.value
        await saved.value
        #expect(client.calls.withLock { $0 } == 2)
        #expect(refresher.status(for: .slack) == .connected)
    }

    @Test func faultedFocusAndVacationResumeOnASlackToken() async throws {
        let supervisor = makeSupervisor()
        let focus = try FocusStoreFixture.make(supervision: supervision(supervisor))
        let vacation = try VacationStoreFixture.make(supervision: supervision(supervisor))
        defer {
            focus.cleanUp()
            vacation.cleanUp()
        }
        focus.store.setEnabled(true)
        vacation.store.setEnabled(true)
        supervisor.report(SlackError.unauthorized, for: .focus)
        supervisor.report(SlackError.unauthorized, for: .vacation)
        #expect(supervisor.health(of: .focus).isFaulted)
        #expect(supervisor.health(of: .vacation).isFaulted)
        let slack = slackStore(ScriptedSlackClient(.success(Self.emptySnapshot)), supervisor: supervisor)
        await refresher(slack: slack, focus: focus.store, vacation: vacation.store).tokenChanged(for: .slack)
        #expect(supervisor.health(of: .focus) == .running)
        #expect(supervisor.health(of: .vacation) == .running)
        #expect(await eventually { vacation.client.direct.directChannelCalls > 0 })
        focus.store.setEnabled(false)
        vacation.store.setEnabled(false)
    }

    @Test func safeModeStaysPausedAndCallsNothing() async throws {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        let focus = try FocusStoreFixture.make(supervision: supervision(supervisor))
        let vacation = try VacationStoreFixture.make(supervision: supervision(supervisor))
        defer {
            focus.cleanUp()
            vacation.cleanUp()
        }
        focus.client.configure { $0.channels = [FocusFixtures.channel()] }
        focus.store.setEnabled(true)
        vacation.store.setEnabled(true)
        let client = ScriptedSlackClient(.success(Self.emptySnapshot))
        let slack = slackStore(client, supervisor: supervisor)
        await refresher(slack: slack, focus: focus.store, vacation: vacation.store).tokenChanged(for: .slack)
        await settle()
        for feature in [FeatureId.focus, .vacation, .slack] {
            #expect(supervisor.health(of: feature) == .paused(.safeMode))
        }
        #expect(client.callCount == 0)
        #expect(focus.client.directChannelCalls == 0)
        #expect(vacation.client.direct.directChannelCalls == 0)
        #expect(vacation.client.mentionCalls == 0)
        focus.store.setEnabled(false)
        vacation.store.setEnabled(false)
    }
}
