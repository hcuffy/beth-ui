import Foundation

public struct McpAuthServerInfo: Equatable, Sendable {
    public var resource: String
    public var issuer: String?
    public var authorizationEndpoint: URL
    public var tokenEndpoint: URL
    public var registrationEndpoint: URL?
    public var scope: String?
    public var sendsIssuerParameter = false

    public var authorizationHost: String { authorizationEndpoint.host(percentEncoded: false) ?? "" }
}

struct McpProtectedResource: Decodable {
    var resource: String?
    var authorizationServers: [String]?
    var scopesSupported: [String]?

    enum CodingKeys: String, CodingKey {
        case resource
        case authorizationServers = "authorization_servers"
        case scopesSupported = "scopes_supported"
    }
}

struct McpAuthorizationServerMetadata: Decodable {
    var issuer: String?
    var authorizationEndpoint: String?
    var tokenEndpoint: String?
    var registrationEndpoint: String?
    var codeChallengeMethodsSupported: [String]?
    var authorizationResponseIssParameterSupported: Bool?

    enum CodingKeys: String, CodingKey {
        case issuer
        case authorizationEndpoint = "authorization_endpoint"
        case tokenEndpoint = "token_endpoint"
        case registrationEndpoint = "registration_endpoint"
        case codeChallengeMethodsSupported = "code_challenge_methods_supported"
        case authorizationResponseIssParameterSupported = "authorization_response_iss_parameter_supported"
    }
}

struct McpAuthMetadataCheck {
    var resource: String
    var expectedIssuer: String
    var scope: String?
    var policy: McpAuthUrlPolicy
}

public struct McpAuthDiscovery: Sendable {
    private let http: any McpAuthHttp

    public init(http: any McpAuthHttp) {
        self.http = http
    }

    public static func canonicalResource(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        components.scheme = components.scheme?.lowercased()
        components.host = components.host?.lowercased()
        components.fragment = nil
        components.query = nil
        if components.path == "/" { components.path = "" }
        return components.string ?? url.absoluteString
    }

    public func discover(serverUrl: URL, challenge: McpAuthChallenge?) async throws(McpAuthError) -> McpAuthServerInfo {
        guard McpAuthUrlPolicy.isAllowed(serverUrl) else { throw .insecureUrl("server") }
        let policy = McpAuthUrlPolicy(serverUrl: serverUrl)
        let resource = Self.canonicalResource(serverUrl)
        let protected = try await protectedResource(for: serverUrl, challenge: challenge, policy: policy)
        var issuerUrl = origin(of: serverUrl)
        var expectedIssuer = issuerUrl.absoluteString
        if let protected {
            guard let named = protected.resource, let namedUrl = URL(string: named), Self.canonicalResource(namedUrl) == resource else {
                throw .discoveryFailed("the resource metadata does not name this server")
            }
            guard let first = protected.authorizationServers?.first else { throw .discoveryFailed("no authorization server is named") }
            issuerUrl = try policy.validated(first, name: "authorization server")
            expectedIssuer = first
        }
        let metadata = try await authorizationServerMetadata(issuer: issuerUrl)
        let scopes = protected?.scopesSupported?.joined(separator: " ")
        let check = McpAuthMetadataCheck(resource: resource, expectedIssuer: expectedIssuer, scope: challenge?.scope ?? scopes, policy: policy)
        return try Self.validated(metadata, check: check)
    }

    static func validated(_ metadata: McpAuthorizationServerMetadata, check: McpAuthMetadataCheck) throws(McpAuthError) -> McpAuthServerInfo {
        guard let issuer = metadata.issuer, trimmed(issuer) == trimmed(check.expectedIssuer) else { throw .issuerMismatch }
        guard let authorization = metadata.authorizationEndpoint, let token = metadata.tokenEndpoint else {
            throw .discoveryFailed("the metadata has no authorization or token endpoint")
        }
        if let methods = metadata.codeChallengeMethodsSupported, !methods.contains("S256") { throw .pkceUnsupported }
        let registration = try metadata.registrationEndpoint.map { (text: String) throws(McpAuthError) in
            try check.policy.validated(text, name: "registration endpoint")
        }
        return McpAuthServerInfo(
            resource: check.resource, issuer: metadata.issuer,
            authorizationEndpoint: try check.policy.validated(authorization, name: "authorization endpoint"),
            tokenEndpoint: try check.policy.validated(token, name: "token endpoint"),
            registrationEndpoint: registration, scope: check.scope,
            sendsIssuerParameter: metadata.authorizationResponseIssParameterSupported ?? false)
    }

    private static func trimmed(_ text: String) -> String {
        text.hasSuffix("/") ? String(text.dropLast()) : text
    }

    private func origin(of url: URL) -> URL {
        var components = URLComponents()
        components.scheme = url.scheme
        components.host = url.host(percentEncoded: false)
        components.port = url.port
        return components.url ?? url
    }

    private func wellKnown(_ name: String, for url: URL, appendingPath: Bool) -> URL? {
        var components = URLComponents()
        components.scheme = url.scheme
        components.host = url.host(percentEncoded: false)
        components.port = url.port
        let path = url.path == "/" ? "" : url.path
        components.path = "/.well-known/\(name)" + (appendingPath ? path : "")
        return components.url
    }

    private func protectedResource(
        for serverUrl: URL, challenge: McpAuthChallenge?, policy: McpAuthUrlPolicy
    ) async throws(McpAuthError) -> McpProtectedResource? {
        var candidates: [URL] = []
        if let url = challenge?.resourceMetadata, policy.permits(url) { candidates.append(url) }
        for appendPath in [true, false] {
            if let url = wellKnown("oauth-protected-resource", for: serverUrl, appendingPath: appendPath), !candidates.contains(url) {
                candidates.append(url)
            }
        }
        for url in candidates {
            if let found: McpProtectedResource = try await fetch(url) { return found }
        }
        return nil
    }

    private func authorizationServerMetadata(issuer: URL) async throws(McpAuthError) -> McpAuthorizationServerMetadata {
        var candidates: [URL] = []
        let path = issuer.path == "/" ? "" : issuer.path
        let paths = [
            wellKnown("oauth-authorization-server", for: issuer, appendingPath: true),
            wellKnown("openid-configuration", for: issuer, appendingPath: true),
            path.isEmpty ? nil : URL(string: origin(of: issuer).absoluteString + path + "/.well-known/openid-configuration"),
        ]
        for url in paths.compactMap({ $0 }) where !candidates.contains(url) { candidates.append(url) }
        for url in candidates {
            if let found: McpAuthorizationServerMetadata = try await fetch(url) { return found }
        }
        throw .discoveryFailed("no authorization server metadata was found")
    }

    private func fetch<Value: Decodable>(_ url: URL) async throws(McpAuthError) -> Value? {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let response: McpAuthResponse
        do { response = try await http.send(request) } catch .responseTooLarge { throw .responseTooLarge } catch { return nil }
        guard response.status == 200 else { return nil }
        return try? JSONDecoder().decode(Value.self, from: response.body)
    }
}
