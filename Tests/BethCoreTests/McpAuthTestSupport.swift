import Foundation
import Synchronization

@testable import BethCore

final class FakeAuthHttp: McpAuthHttp {
    typealias Handler = @Sendable (URLRequest) async -> McpAuthResponse?

    private let handler: Handler
    private let recorded = Mutex<[URLRequest]>([])

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    var requests: [URLRequest] { recorded.withLock { $0 } }

    var requestedUrls: [String] { requests.compactMap { $0.url?.absoluteString } }

    func send(_ request: URLRequest) async throws(McpAuthError) -> McpAuthResponse {
        recorded.withLock { $0.append(request) }
        return await handler(request) ?? McpAuthResponse(status: 404, body: Data())
    }
}

enum McpAuthFixtures {
    static func url(_ text: String) -> URL {
        URL(string: text) ?? URL(fileURLWithPath: "/")
    }

    static let serverUrl = url("https://mcp.example.com/mcp")
    static let issuer = "https://auth.example.com"

    static func json(_ text: String, status: Int = 200) -> McpAuthResponse {
        McpAuthResponse(status: status, body: Data(text.utf8))
    }

    static let resourceMetadata =
        #"{"resource":"https://mcp.example.com/mcp","authorization_servers":["https://auth.example.com"],"scopes_supported":["read","write"]}"#

    static func serverMetadata(issuer: String = issuer, extra: String = "") -> String {
        """
        {"issuer":"\(issuer)","authorization_endpoint":"https://auth.example.com/authorize","token_endpoint":"https://auth.example.com/token",\
        "registration_endpoint":"https://auth.example.com/register","code_challenge_methods_supported":["S256"]\(extra)}
        """
    }

    static let tokenBody =
        #"{"access_token":"access-1","token_type":"Bearer","expires_in":3600,"refresh_token":"refresh-1","scope":"read"}"#

    static func body(of request: URLRequest) -> String {
        String(decoding: request.httpBody ?? Data(), as: UTF8.self)
    }

    static func record(expiresAt: Date?, refreshToken: String? = "refresh-1") -> McpOAuthRecord {
        McpOAuthRecord(
            clientId: "client-1", clientSecret: nil, tokenEndpoint: "https://auth.example.com/token", issuer: issuer,
            accessToken: "access-old", refreshToken: refreshToken, expiresAt: expiresAt, resource: "https://mcp.example.com/mcp")
    }
}
