import Foundation

public struct McpOAuthLoginRequest: Sendable {
    public var accountId: UUID
    public var serverUrl: URL
    public var challenge: McpAuthChallenge?
    public var isStillWanted: @Sendable () async -> Bool

    public init(
        accountId: UUID, serverUrl: URL, challenge: McpAuthChallenge? = nil, isStillWanted: @escaping @Sendable () async -> Bool = { true }
    ) {
        self.accountId = accountId
        self.serverUrl = serverUrl
        self.challenge = challenge
        self.isStillWanted = isStillWanted
    }
}

public struct McpOAuthFlow: Sendable {
    private let http: any McpAuthHttp
    private let presenter: any McpWebAuthPresenting
    private let store: McpOAuthRecordStore
    private let now: @Sendable () -> Date

    public init(
        http: any McpAuthHttp, presenter: any McpWebAuthPresenting, store: McpOAuthRecordStore,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.http = http
        self.presenter = presenter
        self.store = store
        self.now = now
    }

    public func discover(_ request: McpOAuthLoginRequest) async throws(McpAuthError) -> McpAuthServerInfo {
        try await McpAuthDiscovery(http: http).discover(serverUrl: request.serverUrl, challenge: request.challenge)
    }

    public func login(_ request: McpOAuthLoginRequest) async throws(McpAuthError) {
        try await login(request, using: discover(request))
    }

    public func login(_ request: McpOAuthLoginRequest, using info: McpAuthServerInfo) async throws(McpAuthError) {
        let policy = McpAuthUrlPolicy(resource: info.resource)
        guard policy.permits(info.authorizationEndpoint), policy.permits(info.tokenEndpoint) else { throw .insecureUrl("endpoint") }
        let client = try await McpClientRegistration(http: http).register(with: info)
        let authorization = McpAuthorizationRequest(
            endpoint: info.authorizationEndpoint, clientId: client.clientId, pkce: try McpPkce.generate(),
            state: try McpAuthorizationRequest.makeState(), resource: info.resource, scope: info.scope)
        let callback = try await present(authorization.url)
        let issuer = info.issuer.map { McpExpectedIssuer(value: $0, isRequired: info.sendsIssuerParameter) }
        let code = try McpAuthorizationRequest.code(fromCallback: callback, expectedState: authorization.state, issuer: issuer)
        let grant = McpTokenGrant(
            kind: .authorizationCode(code: code, verifier: authorization.pkce.verifier), endpoint: info.tokenEndpoint,
            clientId: client.clientId, clientSecret: client.clientSecret, resource: info.resource)
        let response = try await McpTokenClient(http: http, now: now).request(grant)
        let record = McpOAuthRecord(
            clientId: client.clientId, clientSecret: client.clientSecret, tokenEndpoint: info.tokenEndpoint.absoluteString,
            issuer: info.issuer, accessToken: response.accessToken, refreshToken: response.refreshToken,
            expiresAt: response.expiresAt, resource: info.resource, lifetime: response.lifetime)
        guard await request.isStillWanted() else { throw .cancelled }
        try store.save(record, for: request.accountId)
    }

    private func present(_ url: URL) async throws(McpAuthError) -> URL {
        do {
            return try await presenter.authenticate(url: url, callbackScheme: McpOAuthConstants.callbackScheme)
        } catch let error as McpAuthError {
            throw error
        } catch is CancellationError {
            throw .cancelled
        } catch {
            throw .transport("The login page could not be shown.")
        }
    }
}
