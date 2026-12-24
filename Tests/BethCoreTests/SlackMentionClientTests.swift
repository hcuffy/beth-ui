import Foundation
import Testing

@testable import BethCore

struct SlackMentionClientTests {
    private static let search = """
        {"ok":true,"messages":{"matches":[
        {"ts":"1800000090.000100","user":"U000A","text":"Thread <@U000ME>","permalink":"https://example.slack.com/archives/C000A/p1800000090000100?thread_ts=1800000050.000100&cid=C000A","channel":{"id":"C000A","name":"general"}},
        {"ts":"1800000080.000100","user":"U000B","bot_id":"B000","text":"Bot <@U000ME>","permalink":"https://example.slack.com/archives/C000A/p1800000080000100","channel":{"id":"C000A","name":"general"}},
        {"ts":"1800000070.000100","user":"U000B","text":"Direct <@U000ME>","channel":{"id":"D000B","is_im":true}},
        {"ts":"1800000060.000100","user":"U000C","text":"Shared <@U000ME>","thread_ts":"1800000010.000100","channel":{"id":"C000X","name":"partners","is_ext_shared":true}}]}}
        """

    private func transport(posting reply: String = #"{"ok":true,"ts":"1800000900.000100","channel":"C000A"}"#) -> FakeSlackTransport {
        FakeSlackTransport { method, _ in
            switch method {
            case "search.messages": SlackFixtures.json(Self.search)
            case "chat.postMessage": SlackFixtures.json(reply)
            default: SlackFixtures.json(#"{"ok":true}"#)
            }
        }
    }

    @Test func searchMatchesBecomeMentionMessages() async throws {
        let recording = transport()
        let found = try await SlackClient(token: "test-token", transport: recording).mentionMessages(ofUserId: "U000ME", since: .distantPast)
        #expect(found.map(\.channelId) == ["C000A", "C000A", "D000B", "C000X"])
        #expect(found[0].threadTs == "1800000050.000100")
        #expect(found[0].threadRoot == "1800000050.000100")
        #expect(found[1].botId == "B000")
        #expect(!found[1].isFromPerson)
        #expect(found[1].threadRoot == "1800000080.000100")
        #expect(found[2].isDirect)
        #expect(found[3].isExternal)
        #expect(found[3].threadTs == "1800000010.000100")
        let request = try #require(recording.requests(for: "search.messages").first)
        let query = request.url?.query ?? ""
        #expect(query.contains("sort=timestamp"))
        #expect(query.contains("sort_dir=desc"))
        #expect(request.httpMethod == "GET")
        #expect(request.url?.absoluteString.contains("test-token") == false)
    }

    private func paged(pages: Int) -> FakeSlackTransport {
        FakeSlackTransport { _, query in
            let page = query["page"].flatMap { Int($0) } ?? 1
            let ts = "\(1_800_000_000 - page).000100"
            return SlackFixtures.json(
                #"{"ok":true,"messages":{"paging":{"pages":\#(pages)},"matches":[{"ts":"\#(ts)","user":"U000A","text":"Hi","channel":{"id":"C000A"}}]}}"#
            )
        }
    }

    private func found(pages: Int, since: TimeInterval) async throws -> Int {
        let client = SlackClient(token: "test-token", transport: paged(pages: pages))
        return try await client.mentionMessages(ofUserId: "U000ME", since: Date(timeIntervalSince1970: since)).count
    }

    @Test func mentionsArePagedUpToTheCap() async throws {
        #expect(try await found(pages: 3, since: 0) == 3)
        #expect(try await found(pages: 50, since: 0) == SlackClient.mentionPageLimit)
    }

    @Test func pagingStopsAtMessagesOlderThanTheStart() async throws {
        #expect(try await found(pages: 50, since: 1_799_999_998.5) == 2)
    }

    @Test func aMissingSearchScopeMapsToTheScopeError() async {
        let denied = FakeSlackTransport { _, _ in
            SlackFixtures.json(#"{"ok":false,"error":"missing_scope","needed":"search:read"}"#)
        }
        await #expect(throws: SlackError.missingScope(needed: "search:read")) {
            _ = try await SlackClient(token: "test-token", transport: denied).mentionMessages(ofUserId: "U000ME", since: .distantPast)
        }
    }

    @Test func aThreadReplyPostsWithTheThreadTimestamp() async throws {
        let recording = transport()
        let message = SlackOutgoingMessage(channelId: "C000A", text: "Away", threadTs: "1800000050.000100")
        _ = try await SlackClient(token: "test-token", transport: recording).post(message)
        let body = try #require(recording.requests(for: "chat.postMessage").first?.httpBody)
        let decoded = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(decoded["thread_ts"] as? String == "1800000050.000100")
        #expect(decoded["channel"] as? String == "C000A")
    }

    @Test func aPlainPostCarriesNoThreadTimestamp() async throws {
        let recording = transport()
        _ = try await SlackClient(token: "test-token", transport: recording).post(SlackOutgoingMessage(channelId: "D000A", text: "Away"))
        let body = try #require(recording.requests(for: "chat.postMessage").first?.httpBody)
        let decoded = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(decoded["thread_ts"] == nil)
    }
}
