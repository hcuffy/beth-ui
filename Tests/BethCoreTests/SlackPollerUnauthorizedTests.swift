import Foundation
import Synchronization
import Testing

@testable import BethCore

final class ScriptedSlackClient: SlackReading, Sendable {
    private let result: Mutex<Result<SlackSnapshot, SlackError>>
    private let calls = Mutex(0)

    init(_ result: Result<SlackSnapshot, SlackError>) {
        self.result = Mutex(result)
    }

    var callCount: Int { calls.withLock { $0 } }

    func set(_ newResult: Result<SlackSnapshot, SlackError>) {
        result.withLock { $0 = newResult }
    }

    func snapshot() async throws(SlackError) -> SlackSnapshot {
        calls.withLock { $0 += 1 }
        return try result.withLock { $0 }.get()
    }
}

@MainActor
struct SlackPollerUnauthorizedTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()
    private let emptySnapshot = SlackSnapshot(
        account: SlackAccount(userId: "U000ME", teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/"),
        conversations: [], mentions: [])

    private func store(_ client: ScriptedSlackClient) -> SlackStore {
        var dependencies = SlackStoreDependencies(makeClient: { client })
        dependencies.supervisor = supervisor
        let sleeper = sleeper
        dependencies.sleep = { try await sleeper.sleep($0) }
        return SlackStore(dependencies: dependencies)
    }

    @Test func unauthorizedFaultsSlackAtOnceAndPollingStops() async {
        let client = ScriptedSlackClient(.failure(.unauthorized))
        let store = store(client)
        store.startBackgroundPolling()
        #expect(await eventually { supervisor.health(of: .slack).isFaulted })
        #expect(supervisor.health(of: .slack).report?.message == "Slack rejected the token.")
        #expect(store.state == .failed(message: "Slack rejected the token."))
        sleeper.wake()
        store.viewerAppeared()
        await settle()
        #expect(client.callCount == 1)
        #expect(sleeper.durations.isEmpty)
        store.viewerDisappeared()
        store.stopBackgroundPolling()
    }

    @Test(arguments: [SlackError.missingToken, .missingScope(needed: "im:read")])
    func otherPermanentErrorsAlsoFaultAtOnce(error: SlackError) async {
        let client = ScriptedSlackClient(.failure(error))
        let store = store(client)
        store.startBackgroundPolling()
        #expect(await eventually { supervisor.health(of: .slack).isFaulted })
        await settle()
        #expect(client.callCount == 1)
        store.stopBackgroundPolling()
    }

    @Test func resumeStartsPollingAgain() async {
        let client = ScriptedSlackClient(.failure(.unauthorized))
        let store = store(client)
        store.startBackgroundPolling()
        #expect(await eventually { supervisor.health(of: .slack).isFaulted })
        client.set(.success(emptySnapshot))
        await supervisor.resume(.slack)
        #expect(await eventually { client.callCount == 2 && store.state == .loaded })
        #expect(supervisor.health(of: .slack) == .running)
        #expect(await eventually { sleeper.durations.count == 1 })
        store.stopBackgroundPolling()
    }

    @Test func aTransientErrorRetriesAfterTheLadderDelay() async {
        let client = ScriptedSlackClient(.failure(.http(status: 500)))
        let store = store(client)
        store.startBackgroundPolling()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(30)])
        if case .retrying = supervisor.health(of: .slack) {} else { Issue.record("expected retrying") }
        client.set(.success(emptySnapshot))
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        #expect(sleeper.durations == [.seconds(30), .seconds(120)])
        #expect(supervisor.health(of: .slack) == .running)
        store.stopBackgroundPolling()
    }

    @Test func aRateLimitWaitsForTheServerDelay() async {
        let client = ScriptedSlackClient(.failure(.rateLimited(retryAfterSeconds: 9)))
        let store = store(client)
        store.startBackgroundPolling()
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(9)])
        store.stopBackgroundPolling()
    }

    @Test func aManualRefreshReportsTheErrorToTheSupervisor() async {
        let client = ScriptedSlackClient(.failure(.unauthorized))
        let store = store(client)
        await store.refresh()
        #expect(supervisor.health(of: .slack).isFaulted)
        #expect(store.state == .failed(message: "Slack rejected the token."))
    }

    @Test func aManualRefreshOnAFaultedFeatureResumesIt() async {
        let client = ScriptedSlackClient(.failure(.unauthorized))
        let store = store(client)
        await store.refresh()
        client.set(.success(emptySnapshot))
        await store.refresh()
        #expect(supervisor.health(of: .slack) == .running)
        #expect(store.state == .loaded)
    }
}
