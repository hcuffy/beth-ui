import Foundation
import Testing

@testable import BethCore

struct SlackClientTests {
    private func client(_ transport: FakeSlackTransport) -> SlackClient {
        SlackClient(token: "test-token", transport: transport)
    }

    @Test func requestsUseBearerHeaderAndNeverPutTheTokenInTheUrl() async throws {
        let transport = SlackFixtures.standard()
        _ = try await client(transport).snapshot()
        #expect(!transport.requests.isEmpty)
        for request in transport.requests {
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            #expect(request.httpMethod == "GET")
            #expect(request.httpBody == nil)
            let url = request.url?.absoluteString ?? ""
            #expect(url.hasPrefix("https://slack.com/api/"))
            #expect(!url.contains("test-token"))
        }
    }

    @Test func listCallUsesTheDocumentedParameters() async throws {
        let transport = SlackFixtures.standard()
        _ = try await client(transport).snapshot()
        let lists = transport.requests(for: "users.conversations").compactMap { $0.url?.absoluteString }
        #expect(lists.count == 2)
        #expect(lists.contains { $0.contains("types=im&") || $0.hasSuffix("types=im") })
        #expect(lists.contains { $0.contains("types=mpim") })
        #expect(lists.allSatisfy { $0.contains("exclude_archived=true") && $0.contains("limit=200") })
        let search = try #require(transport.requests(for: "search.messages").first)
        let searchComponents = try #require(search.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
        let items = Dictionary(uniqueKeysWithValues: (searchComponents.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["query"] == "<@U000ME>")
        #expect(items["sort"] == "timestamp")
        #expect(items["count"] == "20")
    }

    @Test func snapshotSelectsOnlyUnreadConversationsAndReadsPreviews() async throws {
        let transport = SlackFixtures.standard()
        let snapshot = try await client(transport).snapshot()
        #expect(snapshot.account == SlackAccount(userId: "U000ME", teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/"))
        #expect(snapshot.conversations.map(\.channelId) == ["D000A", "G000C"])
        let direct = try #require(snapshot.conversations.first)
        #expect(direct.unreadCount == 2)
        #expect(direct.title == "Ann Example")
        #expect(direct.senderName == "Ann Example")
        #expect(direct.preview == "Hi @Zed Example & team, see the doc")
        #expect(direct.link.absoluteString == "slack://channel?team=T000&id=D000A")
        let group = snapshot.conversations[1]
        #expect(group.kind == .groupMessage)
        #expect(group.title == "ann, bo, me")
        #expect(group.preview == "Lunch?")
        #expect(transport.requests(for: "conversations.history").count == 2)
        let history = try #require(transport.requests(for: "conversations.history").first)
        #expect(history.url?.absoluteString.contains("oldest=") == true)
        #expect(history.url?.absoluteString.contains("limit=5") == true)
    }

    @Test func mentionsKeepOnlySlackPermalinksAndFallBackToTheChannelLink() async throws {
        let snapshot = try await client(SlackFixtures.standard()).snapshot()
        #expect(snapshot.mentions.count == 2)
        let first = snapshot.mentions[0]
        #expect(first.channelLabel == "#general")
        #expect(first.text == "ping @Someone")
        #expect(first.link.absoluteString == "https://example.slack.com/archives/C000/p1700000500000200")
        #expect(snapshot.mentions[1].link.absoluteString == "slack://channel?team=T000&id=C001")
    }

    @Test func infoCallsAreCappedAtTheThirtyMostRecentConversations() async throws {
        let channels = (0..<45).map { #"{"id":"D\#(100 + $0)","is_im":true,"user":"U000A","updated":\#(1000 + $0)}"# }.joined(separator: ",")
        let transport = FakeSlackTransport { method, query in
            switch method {
            case "auth.test": SlackFixtures.json(SlackFixtures.auth)
            case "users.conversations": SlackFixtures.json(#"{"ok":true,"channels":[\#(query["types"] == "im" ? channels : "")]}"#)
            case "conversations.info": SlackFixtures.json(#"{"ok":true,"channel":{"id":"x","unread_count_display":0,"last_read":"0"}}"#)
            default: SlackFixtures.json(#"{"ok":true,"messages":{"matches":[]}}"#)
            }
        }
        _ = try await client(transport).snapshot()
        let asked = Set(transport.requests(for: "conversations.info").compactMap { $0.url?.query })
        #expect(asked.count == 30)
        #expect(asked.contains { $0.contains("D144") })
        #expect(!asked.contains { $0.contains("D114") })
    }

    @Test func paginationStopsAfterThreePagesPerKind() async throws {
        let transport = FakeSlackTransport { method, _ in
            switch method {
            case "auth.test": SlackFixtures.json(SlackFixtures.auth)
            case "users.conversations":
                SlackFixtures.json(#"{"ok":true,"channels":[],"response_metadata":{"next_cursor":"more"}}"#)
            default: SlackFixtures.json(#"{"ok":true,"messages":{"matches":[]}}"#)
            }
        }
        _ = try await client(transport).snapshot()
        let calls = transport.requests(for: "users.conversations")
        #expect(calls.count == 6)
        #expect(calls[0].url?.query?.contains("cursor") == false)
        #expect(calls[1].url?.query?.contains("cursor=more") == true)
        #expect(calls[3].url?.query?.contains("types=mpim") == true)
        #expect(calls[3].url?.query?.contains("cursor") == false)
    }

    @Test func okFalseInvalidAuthAndNotAuthedAreUnauthorized() async {
        for code in ["invalid_auth", "not_authed"] {
            let transport = FakeSlackTransport { _, _ in SlackFixtures.json(#"{"ok":false,"error":"\#(code)"}"#) }
            await #expect(throws: SlackError.unauthorized) { try await client(transport).snapshot() }
        }
    }

    @Test func missingScopeNamesTheNeededScope() async {
        let transport = FakeSlackTransport { _, _ in SlackFixtures.json(#"{"ok":false,"error":"missing_scope","needed":"im:read","provided":"x"}"#) }
        await #expect(throws: SlackError.missingScope(needed: "im:read")) { try await client(transport).snapshot() }
        #expect(SlackError.missingScope(needed: "im:read").message.contains("im:read"))
    }

    @Test func http429WithRetryAfterIsRateLimited() async {
        let transport = FakeSlackTransport { _, _ in SlackFixtures.json("{}", status: 429, headers: ["retry-after": "7"]) }
        await #expect(throws: SlackError.rateLimited(retryAfterSeconds: 7)) { try await client(transport).snapshot() }
    }

    @Test func aHugeRetryAfterIsCappedAtOneHour() async {
        let transport = FakeSlackTransport { _, _ in SlackFixtures.json("{}", status: 429, headers: ["retry-after": "999999"]) }
        await #expect(throws: SlackError.rateLimited(retryAfterSeconds: 3600)) { try await client(transport).snapshot() }
    }

    @Test func aCutOffConversationListIsReported() async throws {
        let transport = FakeSlackTransport { method, _ in
            switch method {
            case "auth.test": SlackFixtures.json(SlackFixtures.auth)
            case "users.conversations":
                SlackFixtures.json(#"{"ok":true,"channels":[],"response_metadata":{"next_cursor":"more"}}"#)
            default: SlackFixtures.json(#"{"ok":true,"messages":{"matches":[]}}"#)
            }
        }
        let snapshot = try await client(transport).snapshot()
        #expect(snapshot.problems == [SlackClient.truncatedListProblem])
    }

    @Test func otherFailuresMapToRemoteHttpAndDecoding() async {
        let remote = FakeSlackTransport { _, _ in SlackFixtures.json(#"{"ok":false,"error":"fatal_error"}"#) }
        await #expect(throws: SlackError.remote(code: "fatal_error")) { try await client(remote).snapshot() }
        let http = FakeSlackTransport { _, _ in SlackFixtures.json("{}", status: 500) }
        await #expect(throws: SlackError.http(status: 500)) { try await client(http).snapshot() }
        let garbage = FakeSlackTransport { _, _ in SlackFixtures.json("not json") }
        await #expect(throws: SlackError.self) { try await client(garbage).snapshot() }
    }

    @Test func missingHistoryScopeKeepsTheListAndReportsTheProblem() async throws {
        let transport = FakeSlackTransport { method, query in
            if method == "conversations.history" { return SlackFixtures.json(#"{"ok":false,"error":"missing_scope","needed":"im:history"}"#) }
            return SlackFixtures.respond(method, query)
        }
        let snapshot = try await client(transport).snapshot()
        #expect(snapshot.conversations.map(\.preview) == ["New message", "New message"])
        #expect(snapshot.problems == ["The Slack token lacks the im:history scope."])
    }

    @Test func emptyTokenThrowsMissingToken() async {
        await #expect(throws: SlackError.missingToken) { try await SlackClient(token: "", transport: SlackFixtures.standard()).snapshot() }
    }
}
