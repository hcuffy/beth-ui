import Foundation

public struct TaskHttpResponse: Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data) {
        self.status = status
        self.headers = headers
        self.body = body
    }
}

public protocol TaskHttpTransport: Sendable {
    func send(_ request: URLRequest) async throws(TaskClientError) -> TaskHttpResponse
}

public struct HardenedTaskHttpTransport: TaskHttpTransport {
    private let session: URLSession

    public init() {
        session = HardenedSession.make(configuration: HardenedSession.configuration())
    }

    public func send(_ request: URLRequest) async throws(TaskClientError) -> TaskHttpResponse {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw TaskClientError.transport(message: "No HTTP response.") }
            var headers: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                guard let name = key as? String, let text = value as? String else { continue }
                headers[name.lowercased()] = text
            }
            return TaskHttpResponse(status: http.statusCode, headers: headers, body: data)
        } catch let error as TaskClientError {
            throw error
        } catch {
            throw TaskClientError.transport(message: error.localizedDescription)
        }
    }
}

public enum TaskHttpStatus {
    public static func check(_ response: TaskHttpResponse) throws(TaskClientError) {
        switch response.status {
        case 200..<300: return
        case 401: throw .unauthorized
        case 403 where response.headers["x-ratelimit-remaining"] == "0": throw .rateLimited
        case 403: throw .forbidden
        case 429: throw .rateLimited
        default: throw .http(status: response.status)
        }
    }

    public static func validatedBaseUrl(_ text: String) throws(TaskClientError) -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https", url.host?.isEmpty == false, url.user == nil,
            url.password == nil
        else { throw .invalidBaseUrl }
        return url
    }
}
