import Foundation

public final class SlackClient: SlackReading, SlackReadMarking {
    public static let baseUrl = "https://slack.com/api/"
    static let pageLimit = 3
    static let retryAfterCeiling = 3600
    static let truncatedListProblem = "Slack has more conversations than Beth reads. Some unread messages may be missing."
    static let truncatedReplyProblem = "Slack has more direct messages than Beth reads. Some people may get no automatic reply."
    static let infoLimit = 30
    static let groupInfoLimit = 10
    static let groupUnreadProbeLimit = 20
    static let concurrency = 4
    static let historyLimit = 5
    static let threadPageLimit = 10
    static let mentionCount = 20
    static let mentionPageSize = 100
    static let mentionPageLimit = 5
    static let mentionNameLimit = 5

    let token: String
    let transport: any TaskHttpTransport
    let semaphore = AsyncSemaphore(limit: SlackClient.concurrency)
    let users = SlackUserCache()

    public init(token: String, transport: any TaskHttpTransport = HardenedTaskHttpTransport()) {
        self.token = token
        self.transport = transport
    }

    public func snapshot() async throws(SlackError) -> SlackSnapshot {
        do {
            return try await load()
        } catch {
            throw Self.slackError(error)
        }
    }

    static func slackError(_ error: any Error) -> SlackError {
        if let slack = error as? SlackError { return slack }
        if let task = error as? TaskClientError { return .transport(message: task.message) }
        return .transport(message: error.localizedDescription)
    }

    func makeRequest(_ method: String, query: [String: String]) throws -> URLRequest {
        guard !token.isEmpty else { throw SlackError.missingToken }
        guard var components = URLComponents(string: Self.baseUrl + method) else { throw SlackError.decoding(message: "invalid method") }
        if !query.isEmpty {
            components.queryItems = query.keys.sorted().map { URLQueryItem(name: $0, value: query[$0]) }
        }
        guard let url = components.url else { throw SlackError.decoding(message: "invalid request") }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    func makePostRequest(_ method: String, form: [String: String]) throws -> URLRequest {
        var request = try makeRequest(method, query: [:])
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let pairs = form.keys.sorted().map { "\($0)=\(CodeHostPath.queryValue(form[$0] ?? ""))" }
        request.httpBody = Data(pairs.joined(separator: "&").utf8)
        return request
    }

    func call<Payload: Decodable & Sendable>(_ method: String, query: [String: String] = [:]) async throws -> Payload {
        try await perform(try makeRequest(method, query: query))
    }

    func perform<Payload: Decodable & Sendable>(_ request: URLRequest) async throws -> Payload {
        let response = try await semaphore.withPermit { [transport] in try await transport.send(request) }
        return try Self.decode(response)
    }

    static func decode<Payload: Decodable>(_ response: TaskHttpResponse) throws -> Payload {
        if response.status == 429 {
            let seconds = response.headers["retry-after"].flatMap { Int($0) }
            throw SlackError.rateLimited(retryAfterSeconds: seconds.map { min($0, retryAfterCeiling) })
        }
        if response.status == 401 { throw SlackError.unauthorized }
        guard (200..<300).contains(response.status) else { throw SlackError.http(status: response.status) }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            let envelope = try decoder.decode(SlackEnvelope.self, from: response.body)
            guard envelope.ok else { throw failure(for: envelope) }
            return try decoder.decode(Payload.self, from: response.body)
        } catch let error as SlackError {
            throw error
        } catch {
            throw SlackError.decoding(message: error.localizedDescription)
        }
    }

    static func failure(for envelope: SlackEnvelope) -> SlackError {
        let code = envelope.error ?? "unknown"
        switch code {
        case "invalid_auth", "not_authed", "token_revoked", "token_expired", "account_inactive": return .unauthorized
        case "missing_scope": return .missingScope(needed: ControlCharacterSanitizer.singleLine(envelope.needed ?? "unknown"))
        case "ratelimited": return .rateLimited(retryAfterSeconds: nil)
        default: return .remote(code: String(ControlCharacterSanitizer.singleLine(code).prefix(60)))
        }
    }
}
