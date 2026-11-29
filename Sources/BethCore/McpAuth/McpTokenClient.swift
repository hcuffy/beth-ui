import Foundation

public struct McpTokenGrant: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public enum Kind: Sendable {
        case authorizationCode(code: String, verifier: String)
        case refresh(token: String)
    }

    public var kind: Kind
    public var endpoint: URL
    public var clientId: String
    public var clientSecret: String?
    public var resource: String

    public init(kind: Kind, endpoint: URL, clientId: String, clientSecret: String?, resource: String) {
        self.kind = kind
        self.endpoint = endpoint
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.resource = resource
    }

    public var description: String { "McpTokenGrant(endpoint: \(endpoint.host(percentEncoded: false) ?? ""))" }
    public var debugDescription: String { description }
}

public struct McpTokenResponse: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date?
    public var lifetime: TimeInterval?
    public var scope: String?

    public var description: String { "McpTokenResponse(scope: \(scope ?? ""))" }
    public var debugDescription: String { description }
}

private struct McpTokenPayload: Decodable {
    var accessToken: String?
    var tokenType: String?
    var expiresIn: Double?
    var hasInvalidLifetime = false
    var refreshToken: String?
    var scope: String?
    var error: String?
    var errorDescription: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope, error
        case errorDescription = "error_description"
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accessToken = try? container.decode(String.self, forKey: .accessToken)
        tokenType = try? container.decode(String.self, forKey: .tokenType)
        if let number = try? container.decode(Double.self, forKey: .expiresIn) {
            expiresIn = number
        } else if let text = try? container.decode(String.self, forKey: .expiresIn) {
            expiresIn = Double(text.trimmingCharacters(in: .whitespaces))
        }
        if let expiresIn, !expiresIn.isFinite { hasInvalidLifetime = true }
        refreshToken = try? container.decode(String.self, forKey: .refreshToken)
        scope = try? container.decode(String.self, forKey: .scope)
        error = try? container.decode(String.self, forKey: .error)
        errorDescription = try? container.decode(String.self, forKey: .errorDescription)
    }
}

public struct McpTokenClient: Sendable {
    private let http: any McpAuthHttp
    private let now: @Sendable () -> Date

    public init(http: any McpAuthHttp, now: @escaping @Sendable () -> Date = { Date() }) {
        self.http = http
        self.now = now
    }

    public func request(_ grant: McpTokenGrant) async throws(McpAuthError) -> McpTokenResponse {
        var pairs: [(String, String)] = [("client_id", grant.clientId), ("resource", grant.resource)]
        switch grant.kind {
        case .authorizationCode(let code, let verifier):
            pairs += [
                ("grant_type", "authorization_code"), ("code", code), ("code_verifier", verifier),
                ("redirect_uri", McpOAuthConstants.redirectUri),
            ]
        case .refresh(let token):
            pairs += [("grant_type", "refresh_token"), ("refresh_token", token)]
        }
        if let secret = grant.clientSecret { pairs.append(("client_secret", secret)) }
        let response = try await http.send(McpAuthForm.request(url: grant.endpoint, pairs: pairs))
        let payload = try? JSONDecoder().decode(McpTokenPayload.self, from: response.body)
        guard (200..<300).contains(response.status) else { throw Self.failure(status: response.status, payload: payload) }
        guard let payload, let token = payload.accessToken, !token.isEmpty else { throw .tokenRequestFailed("the answer has no access token") }
        guard payload.tokenType?.lowercased() == "bearer" else { throw .unsupportedTokenType }
        guard !payload.hasInvalidLifetime else { throw .tokenRequestFailed("the answer has an invalid lifetime") }
        let lifetime = payload.expiresIn.map { min(max($0, McpOAuthConstants.minimumLifetime), McpOAuthConstants.maximumLifetime) }
        let refresh = payload.refreshToken.flatMap { $0.isEmpty ? nil : $0 }
        return McpTokenResponse(
            accessToken: token, refreshToken: refresh, expiresAt: lifetime.map { now().addingTimeInterval($0) }, lifetime: lifetime,
            scope: payload.scope)
    }

    private static func failure(status: Int, payload: McpTokenPayload?) -> McpAuthError {
        if payload?.error == "invalid_grant" { return .invalidGrant }
        var reason = "HTTP \(status) \(HttpStatusText.text(for: status))"
        if let code = payload?.error { reason += ", \(McpAuthText.singleLine(code, limit: 60))" }
        if let detail = payload?.errorDescription { reason += ": \(McpAuthText.singleLine(detail))" }
        return .tokenRequestFailed(reason)
    }
}
