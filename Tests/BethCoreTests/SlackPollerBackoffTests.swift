import Foundation
import Testing

@testable import BethCore

@MainActor
struct SlackPollerBackoffTests {
    private let sleeper = FakeSleeper()
    private let supervisor = makeSupervisor()
    private let account = SlackAccount(userId: "U000ME", teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/")

    private func store(_ client: ScriptedSlackClient) -> SlackStore {
        var dependencies = SlackStoreDependencies(makeClient: { client }, now: { supervisionClock })
        dependencies.supervisor = supervisor
        let sleeper = sleeper
        dependencies.sleep = { try await sleeper.sleep($0) }
        return SlackStore(dependencies: dependencies)
    }

    private func link(_ channel: String) -> URL {
        SlackLinkPolicy.channelLink(teamId: "T000", channelId: channel) ?? URL(fileURLWithPath: "/")
    }

    private var populatedSnapshot: SlackSnapshot {
        var conversation = SlackUnreadConversation(channelId: "D000A", kind: .directMessage, title: "Ann Example", link: link("D000A"))
        conversation.unreadCount = 2
        conversation.timestamp = "1700000400.000100"
        var mention = SlackMention(channelId: "C000", timestamp: "1700000500.000200", link: link("C000"))
        mention.text = "ping"
        return SlackSnapshot(account: account, conversations: [conversation], mentions: [mention])
    }

    @Test func aViewerOpeningDuringBackoffDoesNotCallSlackAgain() async {
        let client = ScriptedSlackClient(.failure(.http(status: 500)))
        let store = store(client)
        store.startBackgroundPolling()
        #expect(await eventually { sleeper.durations.count == 1 })
        store.viewerAppeared()
        store.viewerDisappeared()
        store.viewerAppeared()
        await settle()
        #expect(client.callCount == 1)
        #expect(sleeper.durations == [.seconds(30)])
        store.viewerDisappeared()
        store.stopBackgroundPolling()
    }

    @Test func aViewerReopeningAfterTheLoopStoppedStillWaitsForTheScheduledRetry() async {
        let client = ScriptedSlackClient(.failure(.http(status: 500)))
        let store = store(client)
        store.viewerAppeared()
        #expect(await eventually { sleeper.durations.count == 1 })
        store.viewerDisappeared()
        store.viewerAppeared()
        #expect(await eventually { sleeper.durations.count == 2 })
        await settle()
        #expect(client.callCount == 1)
        #expect(sleeper.durations == [.seconds(30), .seconds(30)])
        client.set(.success(populatedSnapshot))
        sleeper.wake()
        #expect(await eventually { client.callCount == 2 })
        store.viewerDisappeared()
    }

    @Test func aViewerOpeningAfterAManualFailureWaitsForTheScheduledRetry() async {
        let client = ScriptedSlackClient(.failure(.http(status: 500)))
        let store = store(client)
        await store.refresh()
        #expect(client.callCount == 1)
        store.viewerAppeared()
        #expect(await eventually { sleeper.durations.count == 1 })
        await settle()
        #expect(client.callCount == 1)
        store.viewerDisappeared()
    }

    @Test func wakingPollsSlackAgainWithoutWaitingForTheInterval() async {
        let client = ScriptedSlackClient(.success(populatedSnapshot))
        let store = store(client)
        store.startBackgroundPolling()
        #expect(await eventually { sleeper.durations.count == 1 })
        store.handleWake()
        #expect(await eventually { client.callCount == 2 })
        store.stopBackgroundPolling()
    }

    @Test func aViewerOpeningWhileFaultedStartsNothing() async {
        let client = ScriptedSlackClient(.failure(.unauthorized))
        let store = store(client)
        await store.refresh()
        store.viewerAppeared()
        await settle()
        #expect(client.callCount == 1)
        #expect(sleeper.durations.isEmpty)
        store.viewerDisappeared()
    }

    @Test func aFaultHidesEveryStoredMessage() async {
        let client = ScriptedSlackClient(.success(populatedSnapshot))
        let store = store(client)
        await store.refresh()
        #expect(store.totalUnread > 0)
        #expect(!store.latestItems.isEmpty)
        client.set(.failure(.unauthorized))
        await store.refresh()
        #expect(supervisor.health(of: .slack).isFaulted)
        #expect(store.totalUnread == 0)
        #expect(store.latestItems.isEmpty)
        #expect(store.conversations.isEmpty)
        #expect(store.mentions.isEmpty)
        #expect(store.unreadMentions.isEmpty)
        #expect(store.item(id: "dm:D000A") == nil)
    }

    @Test func theMessagesComeBackWhenSlackWorksAgain() async {
        let client = ScriptedSlackClient(.success(populatedSnapshot))
        let store = store(client)
        await store.refresh()
        client.set(.failure(.unauthorized))
        await store.refresh()
        client.set(.success(populatedSnapshot))
        await store.refresh()
        #expect(supervisor.health(of: .slack) == .running)
        #expect(store.totalUnread > 0)
        #expect(!store.latestItems.isEmpty)
    }

    @Test func aProbeKeepsStaleMessagesHiddenUntilItSucceeds() async {
        let client = ScriptedSlackClient(.success(populatedSnapshot))
        let store = store(client)
        await store.refresh()
        client.set(.failure(.http(status: 500)))
        for _ in 1...5 { await supervisor.perform(.slack) { try await store.refreshOnce() } }
        #expect(supervisor.health(of: .slack).isFaulted)

        supervisor.beginProbe(.slack)

        #expect(supervisor.isProbing(.slack))
        #expect(supervisor.faultReport(for: .slack) != nil)
        #expect(store.latestItems.isEmpty)
        #expect(store.totalUnread == 0)
        client.set(.success(populatedSnapshot))
        await supervisor.perform(.slack) { try await store.refreshOnce() }
        #expect(!supervisor.isProbing(.slack))
        #expect(supervisor.faultReport(for: .slack) == nil)
        #expect(!store.latestItems.isEmpty)
    }

    @Test func aCancelledRefreshShowsNoError() async {
        let client = ScriptedSlackClient(.failure(.transport(message: "cancelled")))
        let store = store(client)
        let refresh = Task { await store.refresh() }
        refresh.cancel()
        await refresh.value
        #expect(client.callCount == 1)
        #expect(store.state == .notConfigured)
        #expect(supervisor.health(of: .slack) == .running)
    }

    @Test func theStoreRegistersSlackAsSupervised() {
        let fresh = FeatureSupervisor.untracked()
        #expect(fresh.visibleFeatures.isEmpty)
        var dependencies = SlackStoreDependencies(makeClient: { nil })
        dependencies.supervisor = fresh
        _ = SlackStore(dependencies: dependencies)
        #expect(fresh.visibleFeatures == [.slack])
    }
}
