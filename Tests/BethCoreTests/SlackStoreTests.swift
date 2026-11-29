import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class FakeSlackClient: SlackReading, Sendable {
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
struct SlackStoreTests {
    private let account = SlackAccount(userId: "U000ME", teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/")
    private let clock = Date(timeIntervalSince1970: 1_700_001_000)

    private func link(_ channel: String) -> URL {
        SlackLinkPolicy.channelLink(teamId: "T000", channelId: channel) ?? URL(fileURLWithPath: "/")
    }

    private func conversation(_ channel: String, unread: Int = 1, timestamp: String = "1700000400.000100") -> SlackUnreadConversation {
        var value = SlackUnreadConversation(channelId: channel, kind: .directMessage, title: "Ann Example", link: link(channel))
        value.unreadCount = unread
        value.senderName = "Ann Example"
        value.preview = "Hello"
        value.timestamp = timestamp
        return value
    }

    private func mention(_ channel: String = "C000", timestamp: String = "1700000500.000200") -> SlackMention {
        var value = SlackMention(channelId: channel, timestamp: timestamp, link: link(channel))
        value.channelLabel = "#general"
        value.senderName = "Bo Example"
        value.text = "ping"
        return value
    }

    private func snapshot(_ conversations: [SlackUnreadConversation] = [], _ mentions: [SlackMention] = []) -> SlackSnapshot {
        SlackSnapshot(account: account, conversations: conversations, mentions: mentions)
    }

    private func store(
        _ client: FakeSlackClient?, pollInterval: Duration = .seconds(120), seenStorage: SlackSeenStorage? = nil
    ) -> SlackStore {
        let now = clock
        return SlackStore(
            dependencies: SlackStoreDependencies(makeClient: { client }, pollInterval: pollInterval, now: { now }), seenStorage: seenStorage)
    }

    @Test func withoutAClientTheStateIsNotConfigured() async {
        let store = store(nil)
        await store.refresh()
        #expect(store.state == .notConfigured)
        #expect(store.totalUnread == 0)
    }

    @Test func firstLoadFillsDataWithoutCallingBack() async {
        let client = FakeSlackClient(.success(snapshot([conversation("D000A", unread: 2)], [mention()])))
        let store = store(client)
        var received: [[SlackNewMessage]] = []
        store.onNewMessages = { received.append($0) }
        await store.refresh()
        #expect(store.state == .loaded)
        #expect(store.lastRefresh == clock)
        #expect(store.totalUnread == 3)
        #expect(received.isEmpty)
    }

    @Test func newerConversationsAndNewMentionsCallBackOnce() async {
        let client = FakeSlackClient(.success(snapshot([conversation("D000A")], [mention()])))
        let store = store(client)
        var received: [[SlackNewMessage]] = []
        store.onNewMessages = { received.append($0) }
        await store.refresh()
        client.set(
            .success(
                snapshot(
                    [conversation("D000A", unread: 2, timestamp: "1700000600.000100"), conversation("D000B")],
                    [mention(), mention("C001", timestamp: "1700000700.000100")])))
        await store.refresh()
        #expect(received.count == 1)
        let ids = Set(received[0].map(\.id))
        #expect(ids == ["D000A:1700000600.000100", "D000B:1700000400.000100", "C001:1700000700.000100"])
        await store.refresh()
        #expect(received.count == 1)
    }

    @Test func aMentionInsideANewConversationMessageIsNotReportedTwice() async {
        let client = FakeSlackClient(.success(snapshot()))
        let store = store(client)
        var received: [[SlackNewMessage]] = []
        store.onNewMessages = { received.append($0) }
        await store.refresh()
        client.set(.success(snapshot([conversation("D000A", timestamp: "1700000500.000200")], [mention("D000A", timestamp: "1700000500.000200")])))
        await store.refresh()
        #expect(received.first?.count == 1)
    }

    @Test func failedRefreshKeepsOldDataAndShowsTheMessage() async {
        let client = FakeSlackClient(.success(snapshot([conversation("D000A")], [mention()])))
        let store = store(client)
        await store.refresh()
        client.set(.failure(.missingScope(needed: "im:read")))
        await store.refresh()
        #expect(store.state == .failed(message: "The Slack token lacks the im:read scope."))
        #expect(store.conversations.count == 1)
        #expect(store.mentions.count == 1)
        #expect(store.lastRefresh == clock)
    }

    @Test func seenMentionsStopCountingAndAreNotReportedAgain() async throws {
        let directory = NSTemporaryDirectory() + "beth-slack-store-" + UUID().uuidString
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let storage = SlackSeenStorage(paths: BethSupportPaths(directory: directory))
        let client = FakeSlackClient(.success(snapshot([], [mention()])))
        let store = store(client, seenStorage: storage)
        await store.refresh()
        #expect(store.unreadMentions.count == 1)
        store.markSeen(mention())
        #expect(store.unreadMentions.isEmpty)
        #expect(store.totalUnread == 0)
        let reloaded = self.store(client, seenStorage: storage)
        await reloaded.refresh()
        #expect(reloaded.unreadMentions.isEmpty)
        #expect(storage.load(now: clock)["C000"]?.timestamp == "1700000500.000200")
    }

    @Test func mentionsOlderThanTheRetentionAreNeverUnread() async {
        let client = FakeSlackClient(.success(snapshot([], [mention(timestamp: "1690000000.000100")])))
        let store = store(client)
        await store.refresh()
        #expect(store.unreadMentions.isEmpty)
    }

    @Test func latestItemsMixConversationsAndMentionsNewestFirst() async {
        let client = FakeSlackClient(.success(snapshot([conversation("D000A")], [mention()])))
        let store = store(client)
        await store.refresh()
        #expect(store.latestItems.map(\.id) == ["mention:C000:1700000500.000200", "dm:D000A"])
        #expect(store.item(id: "dm:D000A")?.place == "Ann Example")
    }

    @Test func pollingRunsOnlyWhileAViewerIsVisible() async {
        let client = FakeSlackClient(.success(snapshot()))
        let store = store(client, pollInterval: .milliseconds(20))
        try? await Task.sleep(for: .milliseconds(80))
        #expect(client.callCount == 0)
        store.viewerAppeared()
        store.viewerAppeared()
        #expect(await waitUntil { client.callCount >= 3 })
        store.viewerDisappeared()
        #expect(client.callCount >= 3)
        store.viewerDisappeared()
        try? await Task.sleep(for: .milliseconds(60))
        let settled = client.callCount
        try? await Task.sleep(for: .milliseconds(100))
        #expect(client.callCount == settled)
    }
}
