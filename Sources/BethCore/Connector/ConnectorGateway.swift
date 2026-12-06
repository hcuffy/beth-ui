import Foundation

public typealias ConnectorLogSink = @Sendable (String, ConnectorCallOutcome) async -> Void

public struct ConnectorGatewayDependencies: Sendable {
    public var token: @Sendable () -> String?
    public var config: @Sendable () async -> ConnectorRuntimeConfig
    public var tools: any ConnectorToolRunning
    public var log: ConnectorLogSink
    public var rateLimiter: ConnectorRateLimiter
    public var unauthenticatedRateLimiter: ConnectorRateLimiter

    public init(
        token: @escaping @Sendable () -> String?, config: @escaping @Sendable () async -> ConnectorRuntimeConfig,
        tools: any ConnectorToolRunning, log: @escaping ConnectorLogSink, rateLimiter: ConnectorRateLimiter = ConnectorRateLimiter(),
        unauthenticatedRateLimiter: ConnectorRateLimiter = .unauthenticated()
    ) {
        self.token = token
        self.config = config
        self.tools = tools
        self.log = log
        self.rateLimiter = rateLimiter
        self.unauthenticatedRateLimiter = unauthenticatedRateLimiter
    }
}

public final class ConnectorGateway: Sendable {
    private let dependencies: ConnectorGatewayDependencies
    private let handler: ConnectorMcpHandler

    public init(dependencies: ConnectorGatewayDependencies) {
        self.dependencies = dependencies
        handler = ConnectorMcpHandler(tools: dependencies.tools)
    }

    public func admitsHeaders(_ request: ConnectorHttpRequest) -> Bool {
        ConnectorAuth.isAuthorized(header: request.header("authorization"), expectedToken: dependencies.token())
    }

    public func handle(_ request: ConnectorHttpRequest) async -> ConnectorHttpResponse {
        guard admitsHeaders(request) else {
            if case .limited(let seconds) = dependencies.unauthenticatedRateLimiter.check() {
                await dependencies.log("-", .rateLimited)
                return .empty(status: 429, headers: ["Retry-After": String(seconds)])
            }
            await dependencies.log("-", .rejectedAuth)
            return .empty(status: 401, headers: ["WWW-Authenticate": "Bearer"])
        }
        if case .limited(let seconds) = dependencies.rateLimiter.check() {
            await dependencies.log("-", .rateLimited)
            return .empty(status: 429, headers: ["Retry-After": String(seconds)])
        }
        let config = await dependencies.config()
        guard ConnectorOriginPolicy.isAllowed(request.header("origin"), allowedOrigins: config.allowedOrigins) else {
            await dependencies.log("-", .rejectedOrigin)
            return .empty(status: 403)
        }
        guard request.path == ConnectorLimits.endpointPath else { return .empty(status: 404) }
        guard request.method == "POST" else { return .empty(status: 405, headers: ["Allow": "POST"]) }
        guard !request.body.isEmpty else { return .empty(status: 400) }
        let result = await handler.handle(body: request.body, sessionId: request.header("mcp-session-id"), config: config)
        if let call = result.call { await dependencies.log(call.tool, call.outcome) }
        return result.response
    }
}
