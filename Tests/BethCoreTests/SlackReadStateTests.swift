import Foundation
import Testing

@testable import BethCore

struct SlackReadStateTests {
    private func client(_ transport: FakeSlackTransport) -> SlackClient {
        SlackClient(token: "test-token", transport: transport)
    }

    private func transport(infoOverrides: [String: String] = [:], marking: String? = nil) -> FakeSlackTransport {
        FakeSlackTransport { method, query in
            if method == "conversations.info", let override = infoOverrides[query["channel"] ?? ""] { return SlackFixtures.json(override) }
            if method == "conversations.mark" { return SlackFixtures.json(marking ?? #"{"ok":true}"#) }
            return SlackFixtures.respond(method, query)
        }
    }

    private func info(_ channel: String, unread: Int = 0, lastRead: String) -> String {
        #"{"ok":true,"channel":{"id":"\#(channel)","unread_count_display":\#(unread),"last_read":"\#(lastRead)"}}"#
    }

    @Test func aMentionReadInSlackDropsOutOfTheSnapshot() async throws {
        let read = transport(infoOverrides: ["C000": info("C000", lastRead: "1700000500.000200")])
        let snapshot = try await client(read).snapshot()
        #expect(snapshot.mentions.map(\.channelId) == ["C001"])
    }

    @Test func aMentionNewerThanTheReadCursorStays() async throws {
        let unread = transport(infoOverrides: ["C000": info("C000", lastRead: "1700000500.000100")])
        let snapshot = try await client(unread).snapshot()
        #expect(snapshot.mentions.map(\.channelId) == ["C000", "C001"])
    }

    @Test func mentionsStayWhenTheReadCursorCannotBeLoaded() async throws {
        let denied = #"{"ok":false,"error":"missing_scope","needed":"channels:read"}"#
        let blocked = transport(infoOverrides: ["C000": denied, "C001": denied])
        let snapshot = try await client(blocked).snapshot()
        #expect(snapshot.mentions.count == 2)
        #expect(snapshot.problems.isEmpty)
    }

    @Test func eachMentionChannelIsAskedForItsCursorOnce() async throws {
        let recording = transport()
        _ = try await client(recording).snapshot()
        let asked = recording.requests(for: "conversations.info").compactMap { $0.url?.query }.filter { $0.contains("C00") && !$0.contains("D00") }
        #expect(Set(asked).count == asked.count)
        #expect(asked.count == 2)
    }

    @Test func aConversationReadInSlackDropsOutOfTheSnapshot() async throws {
        let read = transport(infoOverrides: ["D000A": info("D000A", unread: 0, lastRead: "1700000400.000100")])
        let snapshot = try await client(read).snapshot()
        #expect(snapshot.conversations.map(\.channelId) == ["G000C"])
    }

    @Test func markReadPostsTheChannelAndTimestampInTheBody() async throws {
        let recording = transport(infoOverrides: ["D000A": info("D000A", unread: 2, lastRead: "1700000100.000000")])
        try await client(recording).markRead(channelId: "D000A", timestamp: "1700000400.000100")
        let request = try #require(recording.requests(for: "conversations.mark").first)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        #expect(String(decoding: try #require(request.httpBody), as: UTF8.self) == "channel=D000A&ts=1700000400.000100")
        #expect(request.url?.absoluteString == "https://slack.com/api/conversations.mark")
    }

    @Test func markReadNeverMovesTheCursorBackwards() async throws {
        let recording = transport(infoOverrides: ["D000A": info("D000A", lastRead: "1700000900.000000")])
        try await client(recording).markRead(channelId: "D000A", timestamp: "1700000400.000100")
        #expect(recording.requests(for: "conversations.mark").isEmpty)
    }

    @Test func markReadNamesTheMissingScope() async {
        let denied = #"{"ok":false,"error":"missing_scope","needed":"im:write","provided":"im:read"}"#
        let recording = transport(infoOverrides: ["D000A": info("D000A", unread: 1, lastRead: "0")], marking: denied)
        await #expect(throws: SlackError.missingScope(needed: "im:write")) {
            try await client(recording).markRead(channelId: "D000A", timestamp: "1700000400.000100")
        }
    }

    @Test func markReadRefusesIdentifiersThatLookWrong() async {
        let recording = transport()
        for (channel, stamp) in [("D000A&x=1", "1.2"), ("", "1.2"), ("D000A", "1.2.3"), ("D000A", "../x"), ("d000a", "1.2")] {
            await #expect(throws: SlackError.remote(code: "invalid_arguments")) {
                try await client(recording).markRead(channelId: channel, timestamp: stamp)
            }
        }
        #expect(recording.requests.isEmpty)
    }
}
