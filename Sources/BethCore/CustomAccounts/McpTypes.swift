import Foundation

public struct McpLaunchSpec: Equatable, Sendable {
    public var command: String
    public var arguments: [String]
    public var environment: [String: String]

    public init(command: String, arguments: [String], environment: [String: String]) {
        self.command = command
        self.arguments = arguments
        self.environment = environment
    }
}

public struct McpHttpSpec: Equatable, Sendable {
    public var url: URL
    public var headers: [String: String]
    public var tokenSource: (any McpAccessTokenSource)?

    public init(url: URL, headers: [String: String], tokenSource: (any McpAccessTokenSource)? = nil) {
        self.url = url
        self.headers = headers
        self.tokenSource = tokenSource
    }

    public static func == (left: McpHttpSpec, right: McpHttpSpec) -> Bool {
        left.url == right.url && left.headers == right.headers && (left.tokenSource == nil) == (right.tokenSource == nil)
    }

    var hasStaticAuthorization: Bool {
        headers.keys.contains { $0.lowercased() == "authorization" }
    }
}

public enum McpEndpoint: Equatable, Sendable {
    case stdio(McpLaunchSpec)
    case http(McpHttpSpec)
}

public typealias McpTestRequest = McpEndpoint

public struct McpServerSummary: Equatable, Sendable {
    public var serverName: String
    public var serverVersion: String
    public var toolCount: Int
    public var toolNames: [String]

    public init(serverName: String, serverVersion: String, toolCount: Int, toolNames: [String]) {
        self.serverName = serverName
        self.serverVersion = serverVersion
        self.toolCount = toolCount
        self.toolNames = toolNames
    }
}

public enum McpTestOutcome: Equatable, Sendable {
    case success(McpServerSummary)
    case failure(message: String, standardErrorTail: String?)
}

public enum McpTestError: Error, Equatable, Sendable {
    case launchFailed(String)
    case closed
    case timedOut(seconds: Int)
    case responseTooLarge
    case invalidResponse(String)
    case rpc(code: Int, message: String)
    case http(status: Int)
    case needsLogin(McpAuthChallenge)
    case transport(String)
    case toolFailed(String)

    public var message: String {
        switch self {
        case .launchFailed(let reason): "Could not start the server: \(reason)"
        case .closed: "The server closed the connection before it answered."
        case .timedOut(let seconds): "The server did not answer within \(seconds) seconds."
        case .responseTooLarge: "The response is larger than 1 MB."
        case .invalidResponse(let reason): "Unexpected response: \(reason)"
        case .rpc(let code, let message): "The server returned an error (\(code)): \(message)"
        case .needsLogin: McpAuthError.needsLogin.message
        case .http(let status): "The server answered with HTTP \(status) \(HttpStatusText.text(for: status))."
        case .transport(let reason): reason
        case .toolFailed(let reason): "The tool reported an error: \(reason)"
        }
    }
}

protocol McpTransport: Sendable {
    func send(_ message: Data, expectingResponseTo id: Int?) async throws -> Data?
    func standardErrorTail() async -> String?
    func close() async
}

public enum McpCommandLine {
    public static func display(command: String, arguments: [String]) -> String {
        ([command] + arguments).map(quoted).joined(separator: " ")
    }

    public static func display(command: String, arguments: [CustomArgument]) -> String {
        let masked = arguments.map { argument -> String in
            if case .plain(let text) = argument { text } else { McpSecretClassifier.maskedPreview }
        }
        return display(command: command, arguments: masked)
    }

    private static func quoted(_ text: String) -> String {
        let safe = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789@%+=:,./-_")
        if !text.isEmpty && text.allSatisfy({ safe.contains($0) }) { return text }
        return "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

public enum HttpStatusText {
    private static let known: [Int: String] = [
        200: "OK", 201: "Created", 202: "Accepted", 204: "No Content", 301: "Moved Permanently", 302: "Found",
        303: "See Other", 307: "Temporary Redirect", 308: "Permanent Redirect", 400: "Bad Request", 401: "Unauthorized",
        403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed", 406: "Not Acceptable", 408: "Request Timeout",
        415: "Unsupported Media Type", 429: "Too Many Requests", 500: "Internal Server Error", 502: "Bad Gateway",
        503: "Service Unavailable", 504: "Gateway Timeout",
    ]

    public static func text(for status: Int) -> String {
        known[status] ?? HTTPURLResponse.localizedString(forStatusCode: status).capitalized
    }
}

extension Duration {
    var wholeSeconds: Int { Int((Double(components.seconds) + Double(components.attoseconds) / 1e18).rounded(.up)) }
}
