import Foundation

public struct McpExpectedIssuer: Sendable {
    public var value: String
    public var isRequired: Bool

    public init(value: String, isRequired: Bool) {
        self.value = value
        self.isRequired = isRequired
    }
}

public struct McpAuthorizationRequest: Sendable {
    public var endpoint: URL
    public var clientId: String
    public var pkce: McpPkce
    public var state: String
    public var resource: String
    public var scope: String?

    public init(endpoint: URL, clientId: String, pkce: McpPkce, state: String, resource: String, scope: String?) {
        self.endpoint = endpoint
        self.clientId = clientId
        self.pkce = pkce
        self.state = state
        self.resource = resource
        self.scope = scope
    }

    public static func makeState() throws(McpAuthError) -> String {
        try McpPkce.randomToken(byteCount: 16)
    }

    public var url: URL {
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) ?? URLComponents()
        var items = components.queryItems ?? []
        items += [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: McpOAuthConstants.redirectUri),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "resource", value: resource),
        ]
        if let scope, !scope.isEmpty { items.append(URLQueryItem(name: "scope", value: scope)) }
        components.queryItems = items
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url ?? endpoint
    }

    public static func code(
        fromCallback url: URL, expectedState: String, issuer: McpExpectedIssuer? = nil
    ) throws(McpAuthError) -> String {
        guard url.scheme?.lowercased() == McpOAuthConstants.callbackScheme, url.host(percentEncoded: false)?.lowercased() == "oauth",
            url.path == "/callback"
        else { throw .invalidCallback("unexpected address") }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard let state = value("state"), constantTimeEquals(state, expectedState) else { throw .stateMismatch }
        if let issuer {
            let received = value("iss")
            guard received == issuer.value || (received == nil && !issuer.isRequired) else {
                throw .invalidCallback("it does not come from the expected login server")
            }
        }
        if let error = value("error") {
            let detail = value("error_description").map { McpAuthText.singleLine($0) } ?? ""
            throw .authorizationDenied(detail.isEmpty ? McpAuthText.singleLine(error) : detail)
        }
        guard let code = value("code"), !code.isEmpty else { throw .invalidCallback("no code") }
        return code
    }

    static func constantTimeEquals(_ left: String, _ right: String) -> Bool {
        let leftBytes = Array(left.utf8)
        let rightBytes = Array(right.utf8)
        var difference = leftBytes.count ^ rightBytes.count
        for index in 0..<max(leftBytes.count, rightBytes.count) {
            let leftByte = index < leftBytes.count ? leftBytes[index] : 0
            let rightByte = index < rightBytes.count ? rightBytes[index] : 0
            difference |= Int(leftByte ^ rightByte)
        }
        return difference == 0
    }
}
