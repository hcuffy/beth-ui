import Foundation
import Testing

@testable import BethCore

struct SlackDirectMessageClientTests {
    private func client(_ transport: FakeSlackTransport) -> SlackClient {
        SlackClient(token: "test-token", transport: transport)
    }

    private func transport(posting reply: String = #"{"ok":true,"ts":"1800000900.000100","channel":"D000A"}"#) -> FakeSlackTransport {
        FakeSlackTransport { method, query in
            switch method {
            case "chat.postMessage": SlackFixtures.json(reply)
            case "conversations.history": SlackFixtures.json(Self.history)
            case "users.conversations": SlackFixtures.json(Self.channels)
            default: SlackFixtures.respond(method, query)
            }
        }
    }

    private static let history = """
        {"ok":true,"messages":[
        {"ts":"1800000070.000100","user":"U000A","text":"Plain"},
        {"ts":"1800000060.000100","bot_id":"B000","text":"From a bot"},
        {"ts":"1800000050.000100","user":"U000A","subtype":"channel_join","text":"joined"},
        {"ts":"1800000040.000100","user":"U000A","app_id":"A000","text":"From an app"}]}
        """

    private static let channels = """
        {"ok":true,"channels":[
        {"id":"D000B","is_im":true,"is_ext_shared":true,"user":"U000B","updated":1800000200000},
        {"id":"D000A","is_im":true,"is_ext_shared":false,"user":"U000A","updated":1800000300000},
        {"id":"G000C","is_mpim":true,"name":"mpdm-ann--bo--me-1","updated":1800000400000}],
        "response_metadata":{"next_cursor":""}}
        """

    @Test func historyDecodesBotSubtypeAndAppFields() async throws {
        let messages = try await client(transport()).messages(in: "D000A", since: "1800000000.000000")
        #expect(messages.map(\.isFromPerson) == [true, false, false, false])
        #expect(messages[1].botId == "B000")
        #expect(messages[2].subtype == "channel_join")
        #expect(messages[3].appId == "A000")
    }

    @Test func historyAsksForMessagesAfterTheGivenTimestamp() async throws {
        let recording = transport()
        _ = try await client(recording).messages(in: "D000A", since: "1800000000.000000")
        let request = try #require(recording.requests(for: "conversations.history").first)
        let query = request.url?.query ?? ""
        #expect(query.contains("channel=D000A"))
        #expect(query.contains("oldest=1800000000.000000"))
        #expect(request.httpMethod == "GET")
    }

    @Test func directChannelsListOnlyOneToOneConversations() async throws {
        let recording = transport()
        let channels = try await client(recording).directChannels()
        #expect(channels.map(\.id) == ["D000A", "D000B"])
        #expect(channels.first?.userId == "U000A")
        let request = try #require(recording.requests(for: "users.conversations").first)
        #expect(request.url?.query?.contains("types=im") == true)
        #expect(request.url?.query?.contains("mpim") == false)
    }

    @Test func directChannelsDecodeTheSlackConnectFlag() async throws {
        let channels = try await client(transport()).directChannels()
        #expect(channels.first { $0.id == "D000A" }?.isExtShared == false)
        #expect(channels.first { $0.id == "D000B" }?.isExtShared == true)
    }

    @Test func postSendsJsonWithTheBearerHeaderAndNoTokenInTheUrl() async throws {
        let recording = transport()
        let text = #"Hey & <b> "quoted" \n done"#
        let timestamp = try await client(recording).post(SlackOutgoingMessage(channelId: "D000A", text: text))
        #expect(timestamp == "1800000900.000100")
        let request = try #require(recording.requests(for: "chat.postMessage").first)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json; charset=utf-8")
        #expect(request.url?.absoluteString == "https://slack.com/api/chat.postMessage")
        #expect(request.url?.absoluteString.contains("test-token") == false)
        let body = try #require(request.httpBody)
        let decoded = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(decoded["channel"] as? String == "D000A")
        #expect(decoded["text"] as? String == text)
        #expect(decoded["unfurl_links"] as? Bool == false)
    }

    @Test func missingScopeMapsToTheScopeError() async {
        let denied = transport(posting: #"{"ok":false,"error":"missing_scope","needed":"chat:write","provided":"im:read"}"#)
        await #expect(throws: SlackError.missingScope(needed: "chat:write")) {
            _ = try await client(denied).post(SlackOutgoingMessage(channelId: "D000A", text: "Hi"))
        }
    }

    @Test func aReplyWithoutATimestampIsAnError() async {
        let broken = transport(posting: #"{"ok":true}"#)
        await #expect(throws: SlackError.self) {
            _ = try await client(broken).post(SlackOutgoingMessage(channelId: "D000A", text: "Hi"))
        }
    }

    @Test func firstNameComesFromTheRealName() async {
        #expect(await client(transport()).firstName(ofUserId: "U000A") == "Ann")
    }
}
