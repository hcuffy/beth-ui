import Foundation

public enum McpServerState: Equatable, Sendable {
    case idle
    case needsConfirmation(commandLine: String)
    case connecting
    case connected(McpServerSummary, [McpToolDescriptor])
    case failed(message: String, standardErrorTail: String?)
    case missingSecret
    case needsLogin(McpAuthChallenge)

    public var tools: [McpToolDescriptor] {
        if case .connected(_, let tools) = self { tools } else { [] }
    }
}

public struct McpRunRequest: Equatable, Sendable {
    public var serverId: UUID
    public var toolName: String
    public var arguments: [String: JsonValue]

    public init(serverId: UUID, toolName: String, arguments: [String: JsonValue]) {
        self.serverId = serverId
        self.toolName = toolName
        self.arguments = arguments
    }
}

public enum McpRunOutcome: Equatable, Sendable {
    case finished(McpToolResult)
    case failed(String)
    case busy
    case cancelled
}

public struct McpServersDependencies: Sendable {
    public var makeClient: @Sendable (McpEndpoint) -> any McpToolClient
    public var resolveEndpoint: @Sendable (CustomMcpConfig) -> McpEndpoint?
    public var tokenSources: McpTokenSourceFactory?
    public var supervisor: FeatureSupervisor?

    public init(
        makeClient: @escaping @Sendable (McpEndpoint) -> any McpToolClient,
        resolveEndpoint: @escaping @Sendable (CustomMcpConfig) -> McpEndpoint?,
        tokenSources: McpTokenSourceFactory? = nil
    ) {
        self.makeClient = makeClient
        self.resolveEndpoint = resolveEndpoint
        self.tokenSources = tokenSources
    }
}
