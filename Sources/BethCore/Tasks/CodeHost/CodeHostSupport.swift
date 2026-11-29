import Foundation

public struct CodeHostConfiguration: Sendable {
    public var baseUrl: String
    public var token: String
    public var transport: any TaskHttpTransport

    public init(baseUrl: String, token: String, transport: any TaskHttpTransport) {
        self.baseUrl = baseUrl
        self.token = token
        self.transport = transport
    }
}

enum CodeHostLimits {
    static let bodyLength = 4000
}

enum CodeHostJson {
    static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws(TaskClientError) -> Value {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw TaskClientError.decoding(message: "Malformed response.")
        }
    }

    static func date(_ text: String?) -> Date {
        guard let text else { return .distantPast }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return date }
        return ISO8601DateFormatter().date(from: text) ?? .distantPast
    }

    static func secureUrl(_ text: String) -> URL? {
        guard let url = URL(string: text), url.scheme?.lowercased() == "https", url.host?.isEmpty == false else { return nil }
        return url
    }

    static func capped(_ text: String?) -> String {
        String((text ?? "").prefix(CodeHostLimits.bodyLength))
    }

    static func deduplicated(_ items: [WorkItem]) -> [WorkItem] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }
}

enum CodeHostPath {
    private static let segmentAllowed: CharacterSet = {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return allowed
    }()

    private static let queryAllowed: CharacterSet = {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=#")
        return allowed
    }()

    static func segment(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: segmentAllowed) ?? ""
    }

    static func segments(_ path: String) -> String {
        path.split(separator: "/").map { segment(String($0)) }.joined(separator: "/")
    }

    static func queryValue(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: queryAllowed) ?? ""
    }
}

struct CodeHostRequest: Sendable {
    var method: String
    var target: String
    var body: Data?
}

struct CodeHostRequester: Sendable {
    let apiBase: String
    let headers: [String: String]
    let transport: any TaskHttpTransport

    func get(_ target: String) async throws(TaskClientError) -> Data {
        try await perform(CodeHostRequest(method: "GET", target: target, body: nil))
    }

    func perform(_ call: CodeHostRequest) async throws(TaskClientError) -> Data {
        guard let url = URL(string: apiBase + call.target) else { throw .remote(message: "The request address is invalid.") }
        var request = URLRequest(url: url)
        request.httpMethod = call.method
        request.timeoutInterval = 30
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        if let body = call.body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let response = try await transport.send(request)
        try TaskHttpStatus.check(response)
        return response.body
    }
}

enum CodeHostBase {
    static func validated(_ configuration: CodeHostConfiguration) throws(TaskClientError) -> URL {
        guard !configuration.token.isEmpty else { throw .missingToken }
        return try TaskHttpStatus.validatedBaseUrl(configuration.baseUrl)
    }

    static func trimmed(_ url: URL) -> String {
        var text = url.absoluteString
        while text.hasSuffix("/") { text.removeLast() }
        for suffix in ["/api/v4", "/api/v3", "/api/graphql", "/api"] where text.lowercased().hasSuffix(suffix) {
            text.removeLast(suffix.count)
            while text.hasSuffix("/") { text.removeLast() }
            break
        }
        return text
    }
}
