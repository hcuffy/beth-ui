import Foundation
import Testing

@testable import BethCore

private final class DelayedSlackTransport: TaskHttpTransport, Sendable {
    let base: FakeSlackTransport
    let delays: [String: Duration]

    init(base: FakeSlackTransport, delays: [String: Duration]) {
        self.base = base
        self.delays = delays
    }

    func send(_ request: URLRequest) async throws(TaskClientError) -> TaskHttpResponse {
        let components = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        let channel = components?.queryItems?.first { $0.name == "channel" }?.value
        if let delay = channel.flatMap({ delays[$0] }) { try? await Task.sleep(for: delay) }
        return try await base.send(request)
    }
}

struct SlackStaggeredSnapshotTests {
    private static let ids = (10..<22).map { "D000\($0)" }

    private static func respond(_ method: String, _ query: [String: String]) -> TaskHttpResponse {
        let channel = query["channel"] ?? ""
        switch method {
        case "users.conversations":
            let rows = ids.enumerated().map { #"{"id":"\#($1)","is_im":true,"user":"U000A","updated":\#(1_700_000_000 + $0)}"# }
            return SlackFixtures.json(#"{"ok":true,"channels":[\#(rows.joined(separator: ","))],"response_metadata":{"next_cursor":""}}"#)
        case "conversations.info":
            return SlackFixtures.json(#"{"ok":true,"channel":{"id":"\#(channel)","unread_count_display":1,"last_read":"1700000000.000000"}}"#)
        case "conversations.history":
            return SlackFixtures.json(#"{"ok":true,"messages":[{"ts":"1700000400.000100","user":"U000A","text":"Hi \#(channel)"}]}"#)
        case "search.messages":
            return SlackFixtures.json(#"{"ok":true,"messages":{"matches":[]}}"#)
        default:
            return SlackFixtures.respond(method, query)
        }
    }

    @Test func everyUnreadConversationIsKeptWhenAnswersArriveAtDifferentTimes() async throws {
        let delays = Dictionary(uniqueKeysWithValues: Self.ids.enumerated().map { ($1, Duration.milliseconds(5 * (12 - $0))) })
        let transport = DelayedSlackTransport(base: FakeSlackTransport(handler: Self.respond), delays: delays)
        let snapshot = try await SlackClient(token: "test-token", transport: transport).snapshot()
        #expect(Set(snapshot.conversations.map(\.channelId)) == Set(Self.ids))
        #expect(snapshot.conversations.allSatisfy { $0.preview == "Hi \($0.channelId)" && $0.unreadCount == 1 })
    }
}
