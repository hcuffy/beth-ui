import Foundation
import Synchronization

@testable import BethCore

final class FakeSlackTransport: TaskHttpTransport, Sendable {
    typealias Handler = @Sendable (String, [String: String]) -> TaskHttpResponse

    private let handler: Handler
    private let storage = Mutex<[URLRequest]>([])

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    var requests: [URLRequest] { storage.withLock { $0 } }

    func requests(for method: String) -> [URLRequest] {
        requests.filter { $0.url?.lastPathComponent == method }
    }

    func send(_ request: URLRequest) async throws(TaskClientError) -> TaskHttpResponse {
        storage.withLock { $0.append(request) }
        let components = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        var query: [String: String] = [:]
        for item in components?.queryItems ?? [] { query[item.name] = item.value ?? "" }
        return handler(request.url?.lastPathComponent ?? "", query)
    }
}

enum SlackFixtures {
    static func json(_ text: String, status: Int = 200, headers: [String: String] = [:]) -> TaskHttpResponse {
        TaskHttpResponse(status: status, headers: headers, body: Data(text.utf8))
    }

    static let auth = #"{"ok":true,"user_id":"U000ME","team_id":"T000","team":"Example Team","url":"https://example.slack.com/"}"#

    static let directChannels = [
        #"{"id":"D000B","is_im":true,"user":"U000B","updated":1700000200000}"#,
        #"{"id":"D000A","is_im":true,"user":"U000A","updated":1700000300000}"#,
    ]

    static let groupChannels = [#"{"id":"G000C","is_mpim":true,"name":"mpdm-ann--bo--me-1","updated":1700000100000}"#]

    static func conversations(types: String) -> String {
        let channels = types.split(separator: ",").flatMap { $0 == "im" ? directChannels : $0 == "mpim" ? groupChannels : [] }
        return #"{"ok":true,"channels":[\#(channels.joined(separator: ","))],"response_metadata":{"next_cursor":""}}"#
    }

    static func info(_ channel: String) -> String {
        switch channel {
        case "D000A": #"{"ok":true,"channel":{"id":"D000A","unread_count_display":2,"last_read":"1700000100.000000"}}"#
        case "G000C": #"{"ok":true,"channel":{"id":"G000C","unread_count_display":1,"last_read":"1700000050.000000"}}"#
        default: #"{"ok":true,"channel":{"id":"D000B","unread_count_display":0,"last_read":"1700000200.000000"}}"#
        }
    }

    static func history(_ channel: String) -> String {
        switch channel {
        case "D000A":
            #"{"ok":true,"messages":[{"ts":"1700000400.000100","user":"U000A","text":"Hi <@U000Z> &amp; team, see <https://example.com/doc|the doc>"}]}"#
        default: #"{"ok":true,"messages":[{"ts":"1700000250.000100","user":"U000C","text":"Lunch?"}]}"#
        }
    }

    static func user(_ id: String) -> String {
        let names = ["U000A": "Ann Example", "U000B": "Bo Example", "U000C": "Cy Example", "U000Z": "Zed Example"]
        let name = names[id] ?? "Someone"
        return
            #"{"ok":true,"user":{"id":"\#(id)","team_id":"T000","name":"login","real_name":"\#(name) Real","profile":{"display_name":"\#(name)"}}}"#
    }

    static let search = """
        {"ok":true,"messages":{"matches":[
        {"ts":"1700000500.000200","user":"U000A","text":"ping <@U000ME>","permalink":"https://example.slack.com/archives/C000/p1700000500000200",
         "channel":{"id":"C000","name":"general","is_im":false,"is_mpim":false}},
        {"ts":"1700000450.000200","user":"U000B","text":"look <@U000ME>","permalink":"https://evil.example.com/archives/C001/p1",
         "channel":{"id":"C001","name":"random"}}]}}
        """

    static func respond(_ method: String, _ query: [String: String]) -> TaskHttpResponse {
        switch method {
        case "auth.test": json(auth)
        case "users.conversations": json(conversations(types: query["types"] ?? ""))
        case "conversations.info": json(info(query["channel"] ?? ""))
        case "conversations.history": json(history(query["channel"] ?? ""))
        case "users.info": json(user(query["user"] ?? ""))
        case "search.messages": json(search)
        default: json(#"{"ok":false,"error":"unknown_method"}"#)
        }
    }

    static func standard() -> FakeSlackTransport {
        FakeSlackTransport { method, query in respond(method, query) }
    }
}
