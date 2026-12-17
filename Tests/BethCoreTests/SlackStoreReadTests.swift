import Foundation
import Synchronization
import Testing

@testable import BethCore

final class MarkingSlackClient: SlackReadMarking, Sendable {
    private let snapshotValue: Mutex<SlackSnapshot>
    private let marks = Mutex<[String]>([])
    private let failures: Mutex<[Character: SlackError]>
    private let snapshots = Mutex(0)

    init(snapshot: SlackSnapshot, failures: [Character: SlackError] = [:]) {
        snapshotValue = Mutex(snapshot)
        self.failures = Mutex(failures)
    }

    var recordedMarks: [String] { marks.withLock { $0 } }
    var snapshotCount: Int { snapshots.withLock { $0 } }

    func set(_ snapshot: SlackSnapshot) {
        snapshotValue.withLock { $0 = snapshot }
    }

    func snapshot() async throws(SlackError) -> SlackSnapshot {
        snapshots.withLock { $0 += 1 }
        return snapshotValue.withLock { $0 }
    }

    func markRead(channelId: String, timestamp: String) async throws(SlackError) {
        marks.withLock { $0.append("\(channelId)@\(timestamp)") }
        if let kind = channelId.first, let error = failures.withLock({ $0[kind] }) { throw error }
    }
}

private struct PlainSlackClient: SlackReading {
    let snapshot: SlackSnapshot

    func snapshot() async throws(SlackError) -> SlackSnapshot { snapshot }
}

@MainActor
struct SlackStoreReadTests {
    private let account = SlackAccount(userId: "U000ME", teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/")
    private let clock = Date(timeIntervalSince1970: 1_700_001_000)

    private func link(_ channel: String) -> URL {
        SlackLinkPolicy.channelLink(teamId: "T000", channelId: channel) ?? URL(fileURLWithPath: "/")
    }

    private func conversation(_ channel: String, timestamp: String) -> SlackUnreadConversation {
        var value = SlackUnreadConversation(channelId: channel, kind: .directMessage, title: "Ann Example", link: link(channel))
        value.unreadCount = 1
        value.timestamp = timestamp
        return value
    }

    private func mention(_ channel: String, timestamp: String) -> SlackMention {
        SlackMention(channelId: channel, timestamp: timestamp, link: link(channel))
    }

    private func snapshot(_ conversations: [SlackUnreadConversation], _ mentions: [SlackMention]) -> SlackSnapshot {
        SlackSnapshot(account: account, conversations: conversations, mentions: mentions)
    }

    private func store(_ client: MarkingSlackClient, interval: Duration = .seconds(120)) -> SlackStore {
        let now = clock
        return SlackStore(dependencies: SlackStoreDependencies(makeClient: { client }, pollInterval: interval, now: { now }))
    }

    @Test func openingAConversationMarksItReadInSlackAndRefreshes() async {
        let client = MarkingSlackClient(snapshot: snapshot([conversation("D000A", timestamp: "1700000400.000100")], []))
        let store = store(client)
        await store.refresh()
        let failure = await store.markRead(store.latestItems)
        #expect(failure == nil)
        #expect(client.recordedMarks == ["D000A@1700000400.000100"])
        #expect(client.snapshotCount == 2)
    }

    @Test func openingAMentionMarksItSeenHereAndReadInSlack() async throws {
        let client = MarkingSlackClient(snapshot: snapshot([], [mention("C000", timestamp: "1700000500.000200")]))
        let store = store(client)
        await store.refresh()
        let item = try #require(store.latestItems.first)
        _ = await store.markRead([item])
        #expect(store.unreadMentions.isEmpty)
        #expect(client.recordedMarks == ["C000@1700000500.000200"])
    }

    @Test func severalItemsInOneChannelSendTheNewestTimestampOnce() async {
        let later = mention("C000", timestamp: "1700000600.000100")
        let earlier = mention("C000", timestamp: "1700000500.000100")
        let client = MarkingSlackClient(snapshot: snapshot([], [earlier, later]))
        let store = store(client)
        await store.refresh()
        _ = await store.markRead(store.latestItems)
        #expect(client.recordedMarks == ["C000@1700000600.000100"])
    }

    @Test func aMissingScopeKeepsTheLocalMarkNamesTheScopeAndSkipsTheSameKind() async {
        let denied = SlackError.missingScope(needed: "im:write")
        let client = MarkingSlackClient(
            snapshot: snapshot(
                [conversation("D000A", timestamp: "1700000400.000100"), conversation("D000B", timestamp: "1700000300.000100")],
                [mention("C000", timestamp: "1700000500.000200")]),
            failures: ["D": denied])
        let store = store(client)
        await store.refresh()
        let failure = await store.markRead(store.latestItems)
        #expect(failure == denied)
        #expect(client.recordedMarks == ["C000@1700000500.000200", "D000A@1700000400.000100"])
        #expect(store.unreadMentions.isEmpty)
        #expect(store.readMarkNotice?.contains("im:write") == true)
    }

    @Test func aSuccessfulMarkClearsTheNotice() async {
        let denied = SlackError.missingScope(needed: "im:write")
        let client = MarkingSlackClient(snapshot: snapshot([conversation("D000A", timestamp: "1700000400.000100")], []), failures: ["D": denied])
        let store = store(client)
        await store.refresh()
        _ = await store.markRead(store.latestItems)
        #expect(store.readMarkNotice != nil)
        let working = MarkingSlackClient(snapshot: snapshot([conversation("D000A", timestamp: "1700000400.000100")], []))
        let fresh = self.store(working)
        await fresh.refresh()
        _ = await fresh.markRead(fresh.latestItems)
        #expect(fresh.readMarkNotice == nil)
    }

    @Test func aRateLimitStopsTheBatch() async {
        let limited = SlackError.rateLimited(retryAfterSeconds: 3)
        let client = MarkingSlackClient(
            snapshot: snapshot([conversation("D000A", timestamp: "1700000400.000100"), conversation("G000C", timestamp: "1700000300.000100")], []),
            failures: ["D": limited])
        let store = store(client)
        await store.refresh()
        let failure = await store.markRead(store.latestItems)
        #expect(failure == limited)
        #expect(client.recordedMarks.count == 1)
    }

    private func unreadAfterFailure(_ error: SlackError) async -> Int {
        let client = MarkingSlackClient(snapshot: snapshot([], [mention("C000", timestamp: "1700000500.000200")]), failures: ["C": error])
        let store = store(client)
        await store.refresh()
        _ = await store.markRead(store.latestItems)
        return store.unreadMentions.count
    }

    @Test func aMentionStaysUnreadWhenSlackRefusesTemporarily() async {
        #expect(await unreadAfterFailure(.rateLimited(retryAfterSeconds: 5)) == 1)
        #expect(await unreadAfterFailure(.transport(message: "offline")) == 1)
        #expect(await unreadAfterFailure(.unauthorized) == 1)
        #expect(await unreadAfterFailure(.http(status: 500)) == 1)
        #expect(await unreadAfterFailure(.remote(code: "channel_not_found")) == 1)
    }

    @Test func aMentionIsSeenWhenTheScopeIsMissing() async {
        #expect(await unreadAfterFailure(.missingScope(needed: "channels:write")) == 0)
    }

    @Test func mentionsAfterABatchStopStayUnread() async {
        let limited = SlackError.rateLimited(retryAfterSeconds: 3)
        let client = MarkingSlackClient(
            snapshot: snapshot([], [mention("C000", timestamp: "1700000500.000200"), mention("C001", timestamp: "1700000600.000200")]),
            failures: ["C": limited])
        let store = store(client)
        await store.refresh()
        _ = await store.markRead(store.latestItems)
        #expect(store.unreadMentions.count == 2)
        #expect(client.recordedMarks.count == 1)
    }

    @Test func withoutAMarkingClientAMentionIsSeenLocally() async {
        let plain = PlainSlackClient(snapshot: snapshot([], [mention("C000", timestamp: "1700000500.000200")]))
        let now = clock
        let store = SlackStore(dependencies: SlackStoreDependencies(makeClient: { plain }, now: { now }))
        await store.refresh()
        _ = await store.markRead(store.latestItems)
        #expect(store.unreadMentions.isEmpty)
    }

    @Test func aMentionReadInSlackLeavesTheNextSnapshot() async {
        let client = MarkingSlackClient(snapshot: snapshot([], [mention("C000", timestamp: "1700000500.000200")]))
        let store = store(client)
        await store.refresh()
        #expect(store.totalUnread == 1)
        client.set(snapshot([], []))
        await store.refresh()
        #expect(store.totalUnread == 0)
    }

    @Test func backgroundPollingRefreshesWithoutAViewerAndSurvivesOneLeaving() async {
        let client = MarkingSlackClient(snapshot: snapshot([], []))
        let store = store(client, interval: .milliseconds(15))
        store.startBackgroundPolling()
        #expect(await waitUntil { client.snapshotCount >= 2 })
        store.viewerAppeared()
        store.viewerDisappeared()
        let before = client.snapshotCount
        #expect(await waitUntil { client.snapshotCount >= before + 2 })
        store.stopBackgroundPolling()
        try? await Task.sleep(for: .milliseconds(60))
        let stopped = client.snapshotCount
        try? await Task.sleep(for: .milliseconds(80))
        #expect(client.snapshotCount == stopped)
    }

    @Test func withoutBackgroundPollingTheLastViewerLeavingStopsPolling() async {
        let client = MarkingSlackClient(snapshot: snapshot([], []))
        let store = store(client, interval: .milliseconds(15))
        store.viewerAppeared()
        #expect(await waitUntil { client.snapshotCount >= 2 })
        store.viewerDisappeared()
        try? await Task.sleep(for: .milliseconds(60))
        let stopped = client.snapshotCount
        try? await Task.sleep(for: .milliseconds(80))
        #expect(client.snapshotCount == stopped)
    }
}
