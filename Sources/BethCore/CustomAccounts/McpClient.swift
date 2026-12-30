import Foundation

public actor McpClient: McpToolClient {
    private struct Session {
        let transport: any McpTransport
        let summary: McpServerSummary
        var nextId: Int
        var initialTools: [McpToolDescriptor]?
    }

    private let endpoint: McpEndpoint
    private let searchPath: ExecutableSearchPath
    private let configuration: McpClientConfiguration
    private let gate = AsyncSemaphore(limit: 1)
    private var session: Session?
    private var isBusy = false
    private var failureCount = 0
    private var lastFailure: ContinuousClock.Instant?
    private var idleTask: Task<Void, Never>?
    private var standardErrorTail: String?

    public init(
        endpoint: McpEndpoint, configuration: McpClientConfiguration = McpClientConfiguration(),
        searchPath: ExecutableSearchPath = .shared
    ) {
        self.endpoint = endpoint
        self.configuration = configuration
        self.searchPath = searchPath
    }

    public init(
        launch: McpLaunchSpec, configuration: McpClientConfiguration = McpClientConfiguration(),
        searchPath: ExecutableSearchPath = .shared
    ) {
        self.init(endpoint: .stdio(launch), configuration: configuration, searchPath: searchPath)
    }

    public func lastStandardErrorTail() -> String? { standardErrorTail }

    public var hasActiveSession: Bool { session != nil }

    public func connect() async throws -> McpServerSummary {
        try await gate.withPermit { try await self.run { try await self.ensureSession().summary } }
    }

    public func listTools() async throws -> [McpToolDescriptor] {
        try await gate.withPermit {
            try await self.run {
                if let tools = await self.takeInitialTools() { return tools }
                let listing = try await self.exchange { transport, id in try await McpToolLister.list(over: transport, firstId: id) }
                await self.advanceIds(to: listing.nextId)
                return listing.tools
            }
        }
    }

    public func call(_ call: McpToolCall) async throws -> McpToolResult {
        try await gate.withPermit {
            try await self.run {
                let hadSession = await self.hasActiveSession
                do {
                    return try await self.exchange { transport, id in try await Self.send(call, id: id, over: transport) }
                } catch McpTestError.closed where hadSession {
                    guard call.isSafeToRetry else { throw McpTestError.transport(Self.unknownResultMessage) }
                    return try await self.exchange { transport, id in try await Self.send(call, id: id, over: transport) }
                }
            }
        }
    }

    public func shutdown() async {
        idleTask?.cancel()
        idleTask = nil
        await discardSession()
    }

    private func run<Value: Sendable>(_ operation: () async throws -> Value) async throws -> Value {
        try Task.checkCancellation()
        idleTask?.cancel()
        isBusy = true
        defer {
            isBusy = false
            scheduleIdleShutdown()
        }
        return try await operation()
    }

    private func takeInitialTools() -> [McpToolDescriptor]? {
        guard let tools = session?.initialTools else { return nil }
        session?.initialTools = nil
        return tools
    }

    private func advanceIds(to nextId: Int) {
        guard let current = session?.nextId else { return }
        session?.nextId = max(current, nextId)
    }

    private func exchange<Value: Sendable>(
        _ operation: @escaping @Sendable (any McpTransport, Int) async throws -> Value
    ) async throws -> Value {
        let active = try await ensureSession()
        session?.nextId += 1
        let id = active.nextId
        do {
            let value = try await withDeadline(on: active.transport, timeout: configuration.callTimeout) { try await operation(active.transport, id) }
            failureCount = 0
            return value
        } catch {
            if error is CancellationError {
                await discardSession()
                throw error
            }
            if case McpTestError.needsLogin = error {
                await discardSession()
                throw error
            }
            if let known = error as? McpTestError, !known.isConnectionLoss { throw error }
            await recordFailure()
            throw error
        }
    }

    static let unknownResultMessage = "The connection was lost; the result is unknown. Check the server before running it again."

    private static func send(_ call: McpToolCall, id: Int, over transport: any McpTransport) async throws -> McpToolResult {
        let request = try JsonRpc.request(id: id, method: "tools/call", params: McpToolCallParams(name: call.name, arguments: call.arguments))
        guard let response = try await transport.send(request, expectingResponseTo: id) else {
            throw McpTestError.invalidResponse("no answer to tools/call")
        }
        return McpToolResult(decoded: try JsonRpc.decodeResult(McpToolCallResult.self, from: response))
    }

    private func ensureSession() async throws -> Session {
        if let session { return session }
        try await waitForBackoff()
        let transport: any McpTransport
        do {
            switch endpoint {
            case .stdio(let launch): transport = try McpStdioTransport(spec: launch, resolver: await searchPath.resolver(for: launch.command))
            case .http(let spec): transport = httpTransport(for: spec)
            }
        } catch {
            await recordFailure()
            throw error
        }
        let handshake = McpHandshake(clientVersion: configuration.clientVersion)
        do {
            let connectTimeout = configuration.connectTimeout ?? configuration.callTimeout
            let result = try await withDeadline(on: transport, timeout: connectTimeout) { try await handshake.connect(over: transport) }
            let created = Session(transport: transport, summary: result.summary, nextId: result.nextId, initialTools: result.tools)
            session = created
            standardErrorTail = nil
            return created
        } catch {
            standardErrorTail = await transport.standardErrorTail()
            await transport.close()
            if error is CancellationError { throw error }
            if case McpTestError.needsLogin = error { throw error }
            await recordFailure()
            throw error
        }
    }

    private func httpTransport(for spec: McpHttpSpec) -> McpHttpTransport {
        let timeout = max(HardenedSession.requestTimeout, TimeInterval(configuration.callTimeout.wholeSeconds) + 5)
        return McpHttpTransport(spec: spec, configuration: configuration.sessionConfiguration(timeout), requestTimeout: timeout)
    }

    private func withDeadline<Value: Sendable>(
        on transport: any McpTransport, timeout: Duration, _ operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let didTimeOut = TimeoutFlag()
        let task = Task { try await operation() }
        let watchdog = Task { [timeout] in
            try await Task.sleep(for: timeout)
            guard didTimeOut.expire() else { return }
            task.cancel()
            await transport.close()
        }
        let result = await withTaskCancellationHandler {
            await task.result
        } onCancel: {
            task.cancel()
            Task { await transport.close() }
        }
        didTimeOut.finish()
        watchdog.cancel()
        if didTimeOut.isSet { throw McpTestError.timedOut(seconds: timeout.wholeSeconds) }
        if case .failure = result { try Task.checkCancellation() }
        return try result.get()
    }

    private func waitForBackoff() async throws {
        guard failureCount > 0, let lastFailure, !configuration.restartBackoff.isEmpty else { return }
        let wait = configuration.restartBackoff[min(failureCount - 1, configuration.restartBackoff.count - 1)]
        let remaining = wait - (ContinuousClock.now - lastFailure)
        if remaining > .zero { try await Task.sleep(for: remaining) }
    }

    private func recordFailure() async {
        failureCount += 1
        lastFailure = .now
        if let transport = session?.transport { standardErrorTail = await transport.standardErrorTail() }
        await discardSession()
    }

    private func discardSession() async {
        guard let current = session else { return }
        session = nil
        await current.transport.close()
    }

    private func scheduleIdleShutdown() {
        idleTask?.cancel()
        idleTask = Task { [idleTimeout = configuration.idleTimeout] in
            try? await Task.sleep(for: idleTimeout)
            guard !Task.isCancelled else { return }
            await self.shutdownIfIdle()
        }
    }

    private func shutdownIfIdle() async {
        guard !isBusy else { return }
        await discardSession()
    }
}
