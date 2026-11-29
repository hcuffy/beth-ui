import Foundation

public struct McpTokenSourceFactory: Sendable {
    private let make: @Sendable (UUID, URL) -> any McpAccessTokenSource

    public init(make: @escaping @Sendable (UUID, URL) -> any McpAccessTokenSource) {
        self.make = make
    }

    public init(provider: McpOAuthTokenProvider) {
        make = { accountId, url in provider.source(for: accountId, resource: url) }
    }

    public func attaching(to endpoint: McpEndpoint, accountId: UUID) -> McpEndpoint {
        guard case .http(var spec) = endpoint, !spec.hasStaticAuthorization else { return endpoint }
        spec.tokenSource = make(accountId, spec.url)
        return .http(spec)
    }
}
