import Foundation
import Testing

@testable import BethCore

struct SlackUnreadSelectionTests {
    private static func transport(
        channels: [String], info: @escaping @Sendable (String) -> String, history: @escaping @Sendable (String) -> String
    ) -> FakeSlackTransport {
        FakeSlackTransport { method, query in
            let channel = query["channel"] ?? ""
            switch method {
            case "users.conversations":
                let wantsGroups = query["types"] == "mpim"
                let listed = channels.filter { $0.contains(#""is_mpim":true"#) == wantsGroups }
                return SlackFixtures.json(#"{"ok":true,"channels":[\#(listed.joined(separator: ","))]}"#)
            case "conversations.info": return SlackFixtures.json(info(channel))
            case "conversations.history": return SlackFixtures.json(history(channel))
            case "search.messages": return SlackFixtures.json(#"{"ok":true,"messages":{"matches":[]}}"#)
            default: return SlackFixtures.respond(method, query)
            }
        }
    }

    @Test func groupMessagesCannotPushAnOlderDirectMessageOutOfTheCheck() async throws {
        let groups = (0..<40).map { #"{"id":"G\#(100 + $0)","is_mpim":true,"name":"mpdm-a--b-1","updated":\#(1_800_000_000 + $0)}"# }
        let direct = #"{"id":"D000A","is_im":true,"user":"U000A","updated":1700000000}"#
        let transport = Self.transport(
            channels: groups + [direct],
            info: { channel in
                channel == "D000A"
                    ? #"{"ok":true,"channel":{"id":"D000A","unread_count_display":9,"last_read":"1699999000.000000"}}"#
                    : #"{"ok":true,"channel":{"id":"\#(channel)","last_read":"1800000100.000000"}}"#
            },
            history: { channel in
                channel == "D000A"
                    ? #"{"ok":true,"messages":[{"ts":"1700000000.000100","user":"U000A","text":"Hi"}]}"# : #"{"ok":true,"messages":[]}"#
            })
        let snapshot = try await SlackClient(token: "test-token", transport: transport).snapshot()
        #expect(snapshot.conversations.map(\.channelId) == ["D000A"])
        #expect(transport.requests(for: "conversations.info").count == SlackClient.groupInfoLimit + 1)
    }

    @Test func aGroupMessageWithoutAnUnreadCountCountsNewerMessagesFromOthers() async throws {
        let transport = Self.transport(
            channels: [#"{"id":"G000C","is_mpim":true,"name":"mpdm-ann--bo--me-1","updated":1700000100}"#],
            info: { _ in #"{"ok":true,"channel":{"id":"G000C","last_read":"1700000050.000000"}}"# },
            history: { _ in
                #"{"ok":true,"messages":[{"ts":"1700000090.000100","user":"U000ME","text":"mine"},{"ts":"1700000080.000100","user":"U000A","text":"Lunch?"},{"ts":"1700000070.000100","user":"U000B","subtype":"channel_join","text":"joined"}]}"#
            })
        let snapshot = try await SlackClient(token: "test-token", transport: transport).snapshot()
        let group = try #require(snapshot.conversations.first)
        #expect(group.kind == .groupMessage)
        #expect(group.unreadCount == 1)
    }

    @Test func aChatThatWasNeverReadIsQueriedFromTheStartAndAQuietGroupStaysHidden() async throws {
        let transport = Self.transport(
            channels: [
                #"{"id":"D000A","is_im":true,"user":"U000A","updated":1700000200}"#,
                #"{"id":"G000C","is_mpim":true,"name":"mpdm-ann--bo--me-1","updated":1700000100}"#,
            ],
            info: { channel in
                channel == "D000A"
                    ? #"{"ok":true,"channel":{"id":"D000A","unread_count_display":2,"last_read":"0000000000.000000"}}"#
                    : #"{"ok":true,"channel":{"id":"G000C","last_read":"0000000000.000000"}}"#
            },
            history: { _ in #"{"ok":true,"messages":[{"ts":"1700000150.000100","user":"U000A","text":"Hi"}]}"# })
        let snapshot = try await SlackClient(token: "test-token", transport: transport).snapshot()
        #expect(snapshot.conversations.map(\.channelId) == ["D000A"])
        let history = try #require(transport.requests(for: "conversations.history").first?.url)
        let items = URLComponents(url: history, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "oldest" }?.value == "0")
        #expect(transport.requests(for: "conversations.history").count == 1)
    }
}
