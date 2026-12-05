import Foundation

public struct McpAuthHttpClient: McpAuthHttp {
    private let configuration: @Sendable () -> URLSessionConfiguration

    public init(configuration: @escaping @Sendable () -> URLSessionConfiguration = { HardenedSession.configuration() }) {
        self.configuration = configuration
    }

    public func send(_ request: URLRequest) async throws(McpAuthError) -> McpAuthResponse {
        guard let url = request.url, McpAuthUrlPolicy.isAllowed(url) else { throw .insecureUrl("request") }
        var hardened = request
        hardened.httpShouldHandleCookies = false
        hardened.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        hardened.timeoutInterval = HardenedSession.requestTimeout
        do {
            return try await McpAuthBodyReader.read(hardened, configuration: configuration(), limit: McpOAuthConstants.responseLimit)
        } catch let error as McpAuthError {
            throw error
        } catch let error as URLError {
            throw .transport(McpAuthText.singleLine(error.localizedDescription))
        } catch {
            throw .transport("The request to the login server failed.")
        }
    }
}

enum McpAuthForm {
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func encode(_ pairs: [(String, String)]) -> Data {
        let text = pairs.map { "\(escape($0.0))=\(escape($0.1))" }.joined(separator: "&")
        return Data(text.utf8)
    }

    static func escape(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    static func request(url: URL, pairs: [(String, String)]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = encode(pairs)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}
