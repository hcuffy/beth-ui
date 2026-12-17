import Foundation
import Synchronization

@testable import BethCore

enum FocusFixtures {
    static let started = Date(timeIntervalSince1970: 1_800_000_000)
    static let ownUserId = "U000ME"

    static func channel(_ id: String = "D000A", user: String? = "U000A") -> SlackDirectChannel {
        SlackDirectChannel(id: id, userId: user, updated: 1_800_000_000)
    }

    static func message(
        _ ts: String, from user: String? = "U000A", botId: String? = nil, appId: String? = nil, subtype: String? = nil, text: String = "Hi"
    ) -> SlackDirectMessage {
        SlackDirectMessage(ts: ts, userId: user, botId: botId, appId: appId, subtype: subtype, text: text)
    }

    static func own(_ ts: String, text: String = "Reply") -> SlackDirectMessage {
        message(ts, from: ownUserId, text: text)
    }

    static func entry(channel: String = "D000A", incoming: String = "1800000050.000100", autoReply: String = "1800000060.000100") -> FocusPendingEntry
    {
        FocusPendingEntry(
            channelId: channel, incomingMessageTs: incoming, senderUserId: "U000A", senderDisplayName: "Ann Example", autoReplyTs: autoReply,
            createdAt: started)
    }
}

final class FakeFocusSlack: SlackDirectMessaging, Sendable {
    struct State {
        var channels: [SlackDirectChannel] = []
        var histories: [String: [SlackDirectMessage]] = [:]
        var posts: [SlackOutgoingMessage] = []
        var postError: SlackError?
        var names: [String: String] = ["U000A": "Ann Example", "U000B": "Bo Example"]
        var historyCalls = 0
        var counter = 0
    }

    private let storage = Mutex(State())

    var posts: [SlackOutgoingMessage] { storage.withLock { $0.posts } }
    var historyCalls: Int { storage.withLock { $0.historyCalls } }

    func configure(_ change: (inout State) -> Void) {
        storage.withLock { change(&$0) }
    }

    func add(_ message: SlackDirectMessage, to channelId: String) {
        storage.withLock { $0.histories[channelId, default: []].append(message) }
    }

    func account() async throws(SlackError) -> SlackAccount {
        SlackAccount(userId: FocusFixtures.ownUserId, teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/")
    }

    func firstName(ofUserId userId: String) async -> String? { "Henry" }

    func displayName(ofUserId userId: String) async -> String {
        storage.withLock { $0.names[userId] ?? "Unknown" }
    }

    func directChannels() async throws(SlackError) -> [SlackDirectChannel] {
        storage.withLock { $0.channels }
    }

    func messages(in channelId: String, since timestamp: String) async throws(SlackError) -> [SlackDirectMessage] {
        storage.withLock { state in
            state.historyCalls += 1
            let floor = SlackTimestamp.value(timestamp)
            return (state.histories[channelId] ?? []).filter { SlackTimestamp.value($0.ts) > floor }
        }
    }

    func post(_ message: SlackOutgoingMessage) async throws(SlackError) -> String {
        try storage.withLock { state throws(SlackError) in
            state.posts.append(message)
            if let error = state.postError { throw error }
            state.counter += 1
            let ts = "1800000060.\(String(format: "%06d", state.counter))"
            state.histories[message.channelId, default: []].append(
                SlackDirectMessage(ts: ts, userId: FocusFixtures.ownUserId, text: message.text))
            return ts
        }
    }
}
