import Foundation

public struct McpRegisteredClient: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public var clientId: String
    public var clientSecret: String?

    public var description: String { "McpRegisteredClient(clientId: \(clientId))" }
    public var debugDescription: String { description }
}

struct McpRegistrationBody: Encodable {
    var clientName = McpOAuthConstants.clientName
    var redirectUris = [McpOAuthConstants.redirectUri]
    var grantTypes = ["authorization_code", "refresh_token"]
    var responseTypes = ["code"]
    var tokenEndpointAuthMethod = "none"

    enum CodingKeys: String, CodingKey {
        case clientName = "client_name"
        case redirectUris = "redirect_uris"
        case grantTypes = "grant_types"
        case responseTypes = "response_types"
        case tokenEndpointAuthMethod = "token_endpoint_auth_method"
    }
}

private struct McpRegistrationResponse: Decodable {
    var clientId: String?
    var clientSecret: String?

    enum CodingKeys: String, CodingKey {
        case clientId = "client_id"
        case clientSecret = "client_secret"
    }
}

public struct McpClientRegistration: Sendable {
    private let http: any McpAuthHttp

    public init(http: any McpAuthHttp) {
        self.http = http
    }

    public func register(with info: McpAuthServerInfo) async throws(McpAuthError) -> McpRegisteredClient {
        guard let endpoint = info.registrationEndpoint else { throw .registrationUnsupported }
        guard McpAuthUrlPolicy(resource: info.resource).permits(endpoint) else { throw .insecureUrl("registration endpoint") }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = try? JSONEncoder().encode(McpRegistrationBody())
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let response = try await http.send(request)
        guard response.status == 200 || response.status == 201 else {
            throw .registrationFailed("HTTP \(response.status) \(HttpStatusText.text(for: response.status))")
        }
        guard let decoded = try? JSONDecoder().decode(McpRegistrationResponse.self, from: response.body),
            let clientId = decoded.clientId, !clientId.isEmpty
        else { throw .registrationFailed("the answer has no client ID") }
        let secret = decoded.clientSecret.flatMap { $0.isEmpty ? nil : $0 }
        return McpRegisteredClient(clientId: clientId, clientSecret: secret)
    }
}
