import Foundation

actor McpHttpTransport: McpTransport {
    private static let chunkSize = 16 * 1024

    private let spec: McpHttpSpec
    private let session: URLSession
    private let requestTimeout: TimeInterval
    private var sessionId: String?
    private var hasInitialized = false
    private var isClosed = false
    private var pendingPingReplies = 0

    init(spec: McpHttpSpec, configuration: URLSessionConfiguration, requestTimeout: TimeInterval = HardenedSession.requestTimeout) {
        self.spec = spec
        self.requestTimeout = requestTimeout
        session = HardenedSession.make(configuration: configuration)
    }

    func send(_ message: Data, expectingResponseTo id: Int?) async throws -> Data? {
        let token = try await currentToken()
        var (bytes, http) = try await perform(message, token: token)
        if http.statusCode == 401 {
            let challenge = McpAuthHeader.parse(http.value(forHTTPHeaderField: "WWW-Authenticate"))
            bytes.task.cancel()
            guard !spec.hasStaticAuthorization else { throw McpTestError.http(status: 401) }
            guard let token, let source = spec.tokenSource else { throw McpTestError.needsLogin(challenge) }
            let fresh = try await refreshed(from: source, rejecting: token, challenge: challenge)
            (bytes, http) = try await perform(message, token: fresh)
            if http.statusCode == 401 {
                bytes.task.cancel()
                throw McpTestError.needsLogin(McpAuthHeader.parse(http.value(forHTTPHeaderField: "WWW-Authenticate")))
            }
        }
        guard (200..<300).contains(http.statusCode) else {
            bytes.task.cancel()
            throw McpTestError.http(status: http.statusCode)
        }
        if let identifier = http.value(forHTTPHeaderField: "Mcp-Session-Id"), !identifier.isEmpty { sessionId = identifier }
        defer { bytes.task.cancel() }
        guard let id else { return nil }
        let isEventStream = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased().contains("text/event-stream")
        let data: Data
        do {
            data = isEventStream ? try await firstEvent(from: bytes, matching: id) : try await body(from: bytes, matching: id)
        } catch let error as URLError {
            throw Self.mapped(error, seconds: requestTimeout)
        }
        hasInitialized = true
        return data
    }

    private func currentToken() async throws -> String? {
        guard let source = spec.tokenSource, !spec.hasStaticAuthorization, McpAuthUrlPolicy.isAllowed(spec.url) else { return nil }
        do {
            return try await source.accessToken()
        } catch let error as McpAuthError {
            throw Self.mapped(error, challenge: McpAuthChallenge())
        }
    }

    private func storedToken() async -> String? {
        guard let source = spec.tokenSource, !spec.hasStaticAuthorization, McpAuthUrlPolicy.isAllowed(spec.url) else { return nil }
        return await source.storedAccessToken()
    }

    private func refreshed(from source: any McpAccessTokenSource, rejecting token: String, challenge: McpAuthChallenge) async throws -> String {
        do {
            return try await source.refreshedAccessToken(rejecting: token)
        } catch let error as McpAuthError {
            throw Self.mapped(error, challenge: challenge)
        }
    }

    private static func mapped(_ error: McpAuthError, challenge: McpAuthChallenge) -> McpTestError {
        if error == .needsLogin { return .needsLogin(challenge) }
        return .transport(error.message)
    }

    private func perform(_ message: Data, token: String?) async throws -> (URLSession.AsyncBytes, HTTPURLResponse) {
        guard !isClosed else { throw McpTestError.transport("The connection is closed.") }
        var request = URLRequest(url: spec.url)
        request.httpMethod = "POST"
        request.httpBody = message
        request.httpShouldHandleCookies = false
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = requestTimeout
        for (name, value) in spec.headers { request.setValue(value, forHTTPHeaderField: name) }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if let sessionId { request.setValue(sessionId, forHTTPHeaderField: "Mcp-Session-Id") }
        if hasInitialized { request.setValue(McpHandshake.protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version") }
        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request)
        } catch let error as URLError {
            throw Self.mapped(error, seconds: requestTimeout)
        }
        guard let http = response as? HTTPURLResponse else { throw McpTestError.invalidResponse("not an HTTP response") }
        return (bytes, http)
    }

    private static func mapped(_ error: URLError, seconds: TimeInterval) -> McpTestError {
        if error.code == .timedOut { return .timedOut(seconds: Int(seconds.rounded(.up))) }
        return .transport(error.localizedDescription)
    }

    func standardErrorTail() -> String? {
        nil
    }

    func close() async {
        guard !isClosed else { return }
        isClosed = true
        if let sessionId {
            var request = URLRequest(url: spec.url)
            request.httpMethod = "DELETE"
            request.timeoutInterval = 2
            for (name, value) in spec.headers { request.setValue(value, forHTTPHeaderField: name) }
            if let token = await storedToken() { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            request.setValue(sessionId, forHTTPHeaderField: "Mcp-Session-Id")
            _ = try? await session.data(for: request)
        }
        session.invalidateAndCancel()
    }

    private func body(from bytes: URLSession.AsyncBytes, matching id: Int) async throws -> Data {
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > McpLineBuffer.defaultLimit { throw McpTestError.responseTooLarge }
        }
        guard JsonRpc.responseId(of: data) == id else {
            throw McpTestError.invalidResponse("the response does not answer request \(id)")
        }
        return data
    }

    private func firstEvent(from bytes: URLSession.AsyncBytes, matching id: Int) async throws -> Data {
        var buffer = McpLineBuffer()
        var parser = ServerSentEventParser()
        var chunk = Data()
        for try await byte in bytes {
            chunk.append(byte)
            guard byte == 0x0A || chunk.count >= Self.chunkSize else { continue }
            defer { chunk.removeAll(keepingCapacity: true) }
            for line in try buffer.append(chunk) {
                let event = parser.feed(line: String(decoding: line, as: UTF8.self))
                guard parser.dataByteCount <= McpLineBuffer.defaultLimit else { throw McpTestError.responseTooLarge }
                if let data = answer(event, id: id) { return data }
            }
        }
        if !chunk.isEmpty { _ = try buffer.append(chunk) }
        if let rest = buffer.flush(), let data = answer(parser.feed(line: String(decoding: rest, as: UTF8.self)), id: id) {
            return data
        }
        if let data = answer(parser.finish(), id: id) { return data }
        throw McpTestError.invalidResponse("the event stream ended without an answer to request \(id)")
    }

    private func answer(_ event: ServerSentEvent?, id: Int) -> Data? {
        guard let data = event?.data.data(using: .utf8) else { return nil }
        if let message = try? JSONDecoder().decode(JsonValue.self, from: data), let reply = JsonRpc.pingReply(to: message) {
            guard pendingPingReplies < JsonRpc.pendingPingReplyLimit else { return nil }
            pendingPingReplies += 1
            Task { await self.post(reply) }
            return nil
        }
        return JsonRpc.responseId(of: data) == id ? data : nil
    }

    private func post(_ reply: Data) async {
        defer { pendingPingReplies -= 1 }
        do {
            let (bytes, _) = try await perform(reply, token: try await currentToken())
            bytes.task.cancel()
        } catch {
            return
        }
    }
}
