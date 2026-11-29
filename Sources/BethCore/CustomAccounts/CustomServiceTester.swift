import Foundation

public enum CustomServiceRequestBuilder {
    public static func build(config: CustomServiceConfig, token: String) -> URLRequest? {
        guard let url = CustomAccountValidator.parsedUrl(config.baseUrl) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue(config.authStyle.headerValue(token: token), forHTTPHeaderField: config.authStyle.headerName)
        request.httpShouldHandleCookies = false
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = HardenedSession.requestTimeout
        return request
    }
}

public struct CustomServiceTester: Sendable {
    private let sessionConfiguration: @Sendable () -> URLSessionConfiguration

    public init(sessionConfiguration: @escaping @Sendable () -> URLSessionConfiguration = { HardenedSession.configuration() }) {
        self.sessionConfiguration = sessionConfiguration
    }

    public func test(_ request: URLRequest) async -> CustomTestResult {
        let session = HardenedSession.make(configuration: sessionConfiguration())
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            bytes.task.cancel()
            guard let http = response as? HTTPURLResponse else {
                return CustomTestResult(isSuccess: false, summary: "The server did not answer with HTTP.")
            }
            let status = http.statusCode
            return CustomTestResult(
                isSuccess: (200..<300).contains(status), summary: "HTTP \(status) \(HttpStatusText.text(for: status))")
        } catch {
            return CustomTestResult(isSuccess: false, summary: Self.describe(error))
        }
    }

    private static func describe(_ error: any Error) -> String {
        guard let urlError = error as? URLError else { return error.localizedDescription }
        switch urlError.code {
        case .timedOut: return "The request timed out after 10 seconds."
        case .cancelled: return "The request was cancelled."
        default: return urlError.localizedDescription
        }
    }
}
