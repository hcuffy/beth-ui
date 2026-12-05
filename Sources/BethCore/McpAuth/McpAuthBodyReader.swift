import Foundation
import Synchronization

final class McpAuthBodyReader: NSObject, URLSessionDataDelegate, Sendable {
    private struct ReadState {
        var body = Data()
        var response: HTTPURLResponse?
        var isTooLarge = false
        var hasNonHttpResponse = false
        var continuation: CheckedContinuation<Result<McpAuthResponse, any Error>, Never>?
    }

    private let limit: Int
    private let state = Mutex(ReadState())

    private init(limit: Int) {
        self.limit = limit
    }

    static func read(_ request: URLRequest, configuration: URLSessionConfiguration, limit: Int) async throws -> McpAuthResponse {
        let reader = McpAuthBodyReader(limit: limit)
        let session = URLSession(configuration: configuration, delegate: reader, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: request)
        return try await withTaskCancellationHandler {
            try await withCheckedResultContinuation { continuation in
                reader.state.withLock { $0.continuation = continuation }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
        let http = response as? HTTPURLResponse
        let isDeclaredTooLarge = response.expectedContentLength > Int64(limit)
        state.withLock { readState in
            readState.response = http
            readState.hasNonHttpResponse = http == nil
            if isDeclaredTooLarge { readState.isTooLarge = true }
        }
        return http == nil || isDeclaredTooLarge ? .cancel : .allow
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let isOverLimit = state.withLock { readState in
            guard !readState.isTooLarge else { return false }
            guard readState.body.count + data.count <= limit else {
                readState.isTooLarge = true
                return true
            }
            readState.body.append(data)
            return false
        }
        if isOverLimit { dataTask.cancel() }
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? {
        guard let original = task.originalRequest?.url, let target = request.url, RedirectPolicy.allows(from: original, to: target) else {
            return nil
        }
        return request
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let (continuation, result) = state.withLock { readState in
            let continuation = readState.continuation
            readState.continuation = nil
            return (continuation, Self.result(of: readState, error: error))
        }
        continuation?.resume(returning: result)
    }

    private static func result(of readState: ReadState, error: (any Error)?) -> Result<McpAuthResponse, any Error> {
        if readState.isTooLarge { return .failure(McpAuthError.responseTooLarge) }
        if readState.hasNonHttpResponse { return .failure(McpAuthError.transport("The login server did not answer with HTTP.")) }
        if let urlError = error as? URLError { return .failure(McpAuthError.transport(McpAuthText.singleLine(urlError.localizedDescription))) }
        if error != nil { return .failure(McpAuthError.transport("The request to the login server failed.")) }
        guard let http = readState.response else { return .failure(McpAuthError.transport("The login server did not answer with HTTP.")) }
        return .success(McpAuthResponse(status: http.statusCode, body: readState.body))
    }
}
