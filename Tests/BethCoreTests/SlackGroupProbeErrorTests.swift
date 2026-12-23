import Foundation
import Testing

@testable import BethCore

struct SlackGroupProbeErrorTests {
    private static let group = #"{"id":"G000C","is_mpim":true,"name":"mpdm-ann--bo--me-1","updated":1700000100}"#
    private static let groupInfo = #"{"ok":true,"channel":{"id":"G000C","last_read":"1700000050.000000"}}"#

    private static func transport(history: TaskHttpResponse) -> FakeSlackTransport {
        FakeSlackTransport { method, query in
            switch method {
            case "users.conversations":
                let listed = query["types"] == "mpim" ? group : ""
                return SlackFixtures.json(#"{"ok":true,"channels":[\#(listed)]}"#)
            case "conversations.info": return SlackFixtures.json(groupInfo)
            case "conversations.history": return history
            case "search.messages": return SlackFixtures.json(#"{"ok":true,"messages":{"matches":[]}}"#)
            default: return SlackFixtures.respond(method, query)
            }
        }
    }

    @Test func aRateLimitWhileCountingGroupMessagesFailsTheSnapshotWithTheServerDelay() async {
        let transport = Self.transport(history: SlackFixtures.json("{}", status: 429, headers: ["retry-after": "30"]))
        await #expect(throws: SlackError.rateLimited(retryAfterSeconds: 30)) {
            try await SlackClient(token: "test-token", transport: transport).snapshot()
        }
    }

    @Test func aRejectedTokenWhileCountingGroupMessagesFailsTheSnapshot() async {
        let transport = Self.transport(history: SlackFixtures.json(#"{"ok":false,"error":"invalid_auth"}"#))
        await #expect(throws: SlackError.unauthorized) {
            try await SlackClient(token: "test-token", transport: transport).snapshot()
        }
    }

    @Test func aMissingGroupHistoryScopeLeavesTheGroupHiddenWithoutFailing() async throws {
        let transport = Self.transport(history: SlackFixtures.json(#"{"ok":false,"error":"missing_scope","needed":"mpim:history"}"#))
        let snapshot = try await SlackClient(token: "test-token", transport: transport).snapshot()
        #expect(snapshot.conversations.isEmpty)
    }
}
