import Foundation
import Testing

@testable import BethCore

struct SlackExternalDirectTests {
    private func channels(_ lines: String) -> String {
        #"{"ok":true,"channels":["# + lines + #"],"response_metadata":{"next_cursor":""}}"#
    }

    private func user(_ id: String, extra: String = "") -> String {
        #"{"ok":true,"user":{"id":"\#(id)","name":"login"\#(extra)}}"#
    }

    private func client(listing: String, users: @escaping @Sendable (String) -> String) -> (SlackClient, FakeSlackTransport) {
        let transport = FakeSlackTransport { method, query in
            switch method {
            case "users.conversations": SlackFixtures.json(listing)
            case "users.info": SlackFixtures.json(users(query["user"] ?? ""))
            default: SlackFixtures.respond(method, query)
            }
        }
        return (SlackClient(token: "test-token", transport: transport), transport)
    }

    @Test func isSharedFlagMarksTheChannelExternalWithoutALookup() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"is_shared":true,"user":"U000A","updated":1800000300000}"#)
        let (slack, transport) = client(listing: listing) { self.user($0) }
        let result = try await slack.directChannels()
        #expect(result.first?.isExtShared == true)
        #expect(transport.requests(for: "users.info").isEmpty)
    }

    @Test func aForeignContextTeamMarksTheChannelExternal() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"context_team_id":"T999","user":"U000A","updated":1800000300000}"#)
        let (slack, _) = client(listing: listing) { self.user($0) }
        #expect(try await slack.directChannels().first?.isExtShared == true)
    }

    @Test func aStrangerUserMarksTheChannelExternalWhenTheListOmitsFlags() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"user":"U000A","updated":1800000300000}"#)
        let (slack, _) = client(listing: listing) { self.user($0, extra: #","is_stranger":true"#) }
        #expect(try await slack.directChannels().first?.isExtShared == true)
    }

    @Test func aUserFromAnotherTeamMarksTheChannelExternal() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"user":"U000A","updated":1800000300000}"#)
        let (slack, _) = client(listing: listing) { self.user($0, extra: #","team_id":"T999""#) }
        #expect(try await slack.directChannels().first?.isExtShared == true)
    }

    @Test func aUserFromTheSameTeamStaysInternal() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"context_team_id":"T000","user":"U000A","updated":1800000300000}"#)
        let (slack, _) = client(listing: listing) { self.user($0, extra: #","team_id":"T000","is_stranger":false"#) }
        #expect(try await slack.directChannels().first?.isExtShared == false)
    }

    @Test func aFailedLookupTreatsTheUserAsExternal() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"user":"U000A","updated":1800000300000}"#)
        let (slack, _) = client(listing: listing) { _ in #"{"ok":false,"error":"missing_scope","needed":"users:read"}"# }
        #expect(try await slack.directChannels().first?.isExtShared == true)
    }

    @Test func anUnknownUserTeamIsExternalAndNotCached() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"user":"U000A","updated":1800000300000}"#)
        let (slack, transport) = client(listing: listing) { self.user($0) }
        #expect(try await slack.directChannels().first?.isExtShared == true)
        _ = try await slack.directChannels()
        #expect(transport.requests(for: "users.info").count == 2)
    }

    @Test func anUnknownOwnTeamIsExternalAndNotCached() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"user":"U000A","updated":1800000300000}"#)
        let transport = FakeSlackTransport { method, query in
            switch method {
            case "users.conversations": SlackFixtures.json(listing)
            case "users.info": SlackFixtures.json(#"{"ok":true,"user":{"id":"U000A","name":"login","team_id":"T000"}}"#)
            case "auth.test": SlackFixtures.json(#"{"ok":false,"error":"internal_error"}"#)
            default: SlackFixtures.respond(method, query)
            }
        }
        let slack = SlackClient(token: "test-token", transport: transport)
        #expect(try await slack.directChannels().first?.isExtShared == true)
        _ = try await slack.directChannels()
        #expect(transport.requests(for: "users.info").count == 2)
    }

    @Test func theVerdictIsCachedPerUser() async throws {
        let listing = channels(#"{"id":"D000A","is_im":true,"user":"U000A","updated":1800000300000}"#)
        let (slack, transport) = client(listing: listing) { self.user($0, extra: #","team_id":"T000","is_stranger":true"#) }
        _ = try await slack.directChannels()
        let second = try await slack.directChannels()
        #expect(second.first?.isExtShared == true)
        #expect(transport.requests(for: "users.info").count == 1)
    }

    @Test func channelOrderIsKept() async throws {
        let listing = channels(
            #"{"id":"D000B","is_im":true,"user":"U000B","updated":1800000200000},"#
                + #"{"id":"D000A","is_im":true,"user":"U000A","updated":1800000300000}"#)
        let (slack, _) = client(listing: listing) { self.user($0) }
        #expect(try await slack.directChannels().map(\.id) == ["D000A", "D000B"])
    }
}
