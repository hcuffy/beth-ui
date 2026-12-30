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
        var historyDelays: [String: Duration] = [:]
        var directChannelCalls = 0
        var sinceRequests: [String: [String]] = [:]
        var readError: SlackError?
        var isListTruncated = false
        var scopes: Set<String>?
        var onHistory: (@Sendable () async -> Void)?
        var counter = 0
        var onPost: (@Sendable () async -> Void)?

        mutating func bump(_ channelId: String, to ts: String) {
            guard let index = channels.firstIndex(where: { $0.id == channelId }) else { return }
            channels[index].updated = max(channels[index].updated, SlackTimestamp.value(ts))
        }
    }

    private let storage = Mutex(State())

    var posts: [SlackOutgoingMessage] { storage.withLock { $0.posts } }
    var historyCalls: Int { storage.withLock { $0.historyCalls } }
    var directChannelCalls: Int { storage.withLock { $0.directChannelCalls } }

    func sinceRequests(for channelId: String) -> [String] {
        storage.withLock { $0.sinceRequests[channelId] ?? [] }
    }

    func configure(_ change: (inout State) -> Void) {
        storage.withLock { change(&$0) }
    }

    func add(_ message: SlackDirectMessage, to channelId: String) {
        storage.withLock { state in
            state.histories[channelId, default: []].append(message)
            state.bump(channelId, to: message.ts)
        }
    }

    func account() async throws(SlackError) -> SlackAccount {
        SlackAccount(
            userId: FocusFixtures.ownUserId, teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/",
            grantedScopes: storage.withLock { $0.scopes })
    }

    func firstName(ofUserId userId: String) async -> String? { "Alex" }

    func displayName(ofUserId userId: String) async -> String {
        storage.withLock { $0.names[userId] ?? "Unknown" }
    }

    func directChannelList() async throws(SlackError) -> SlackDirectChannelList {
        try storage.withLock { state throws(SlackError) in
            state.directChannelCalls += 1
            if let error = state.readError { throw error }
            return SlackDirectChannelList(channels: state.channels, isTruncated: state.isListTruncated)
        }
    }

    func messages(in channelId: String, since timestamp: String) async throws(SlackError) -> [SlackDirectMessage] {
        if let delay = storage.withLock({ $0.historyDelays[channelId] }) { try? await Task.sleep(for: delay) }
        if let hook = storage.withLock({ $0.onHistory }) { await hook() }
        return try storage.withLock { state throws(SlackError) in
            state.historyCalls += 1
            state.sinceRequests[channelId, default: []].append(timestamp)
            if let error = state.readError { throw error }
            let floor = SlackTimestamp.value(timestamp)
            return (state.histories[channelId] ?? []).filter { SlackTimestamp.value($0.ts) >= floor }
        }
    }

    func post(_ message: SlackOutgoingMessage) async throws(SlackError) -> String {
        if let hook = storage.withLock({ $0.onPost }) { await hook() }
        return try storage.withLock { state throws(SlackError) in
            state.posts.append(message)
            if let error = state.postError { throw error }
            state.counter += 1
            let ts = "1800000060.\(String(format: "%06d", state.counter))"
            state.histories[message.channelId, default: []].append(
                SlackDirectMessage(ts: ts, userId: FocusFixtures.ownUserId, text: message.text))
            state.bump(message.channelId, to: ts)
            return ts
        }
    }
}
