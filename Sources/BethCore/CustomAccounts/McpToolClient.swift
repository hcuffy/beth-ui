import Foundation

public struct McpToolCall: Equatable, Sendable {
    public var name: String
    public var arguments: [String: JsonValue]
    public var isSafeToRetry: Bool

    public init(name: String, arguments: [String: JsonValue] = [:], isSafeToRetry: Bool = false) {
        self.name = name
        self.arguments = arguments
        self.isSafeToRetry = isSafeToRetry
    }

    public init(name: String, arguments: [String: String], isSafeToRetry: Bool = false) {
        self.name = name
        self.arguments = arguments.mapValues { JsonValue.string($0) }
        self.isSafeToRetry = isSafeToRetry
    }
}

public protocol McpToolClient: Sendable {
    func connect() async throws -> McpServerSummary
    func listTools() async throws -> [McpToolDescriptor]
    func call(_ call: McpToolCall) async throws -> McpToolResult
    func callTool(_ call: McpToolCall) async throws -> String
    func lastStandardErrorTail() async -> String?
    func shutdown() async
}

extension McpToolClient {
    public func callTool(_ call: McpToolCall) async throws -> String {
        let result = try await self.call(call)
        if result.isError { throw McpTestError.toolFailed(result.text.isEmpty ? "no details" : result.text) }
        return result.text
    }

    public func lastStandardErrorTail() async -> String? { nil }
}

public struct McpClientConfiguration: Sendable {
    public var clientVersion = "1.0"
    public var idleTimeout: Duration = .seconds(60)
    public var callTimeout: Duration = .seconds(15)
    public var connectTimeout: Duration?
    public var restartBackoff: [Duration] = [.milliseconds(500), .seconds(2), .seconds(8), .seconds(30)]
    var sessionConfiguration: @Sendable (TimeInterval) -> URLSessionConfiguration = { HardenedSession.configuration(timeout: $0) }

    public init() {}
}

extension McpTestError {
    var isConnectionLoss: Bool {
        switch self {
        case .rpc, .toolFailed: false
        default: true
        }
    }
}
