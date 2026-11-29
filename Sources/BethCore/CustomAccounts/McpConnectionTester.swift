import Foundation
import Synchronization

public struct McpConnectionTester: Sendable {
    public static let timeout: Duration = .seconds(15)

    public var searchPath: ExecutableSearchPath = .shared

    private let clientVersion: String
    private let timeout: Duration
    private let sessionConfiguration: @Sendable () -> URLSessionConfiguration

    public init(
        clientVersion: String = "1.0",
        timeout: Duration = McpConnectionTester.timeout,
        sessionConfiguration: @escaping @Sendable () -> URLSessionConfiguration = { HardenedSession.configuration() }
    ) {
        self.clientVersion = clientVersion
        self.timeout = timeout
        self.sessionConfiguration = sessionConfiguration
    }

    public func test(_ request: McpTestRequest) async -> McpTestOutcome {
        let transport: any McpTransport
        do {
            switch request {
            case .stdio(let spec): transport = try McpStdioTransport(spec: spec, resolver: await searchPath.resolver(for: spec.command))
            case .http(let spec): transport = McpHttpTransport(spec: spec, configuration: sessionConfiguration())
            }
        } catch {
            return .failure(message: Self.message(for: error), standardErrorTail: nil)
        }
        let didTimeOut = TimeoutFlag()
        let handshake = McpHandshake(clientVersion: clientVersion)
        let task = Task { try await handshake.run(over: transport) }
        let watchdog = Task { [timeout] in
            try await Task.sleep(for: timeout)
            guard didTimeOut.expire() else { return }
            task.cancel()
            await transport.close()
        }
        let result = await task.result
        didTimeOut.finish()
        watchdog.cancel()
        let tail = await transport.standardErrorTail()
        await transport.close()
        switch result {
        case .success(let summary):
            return .success(summary)
        case .failure(let error):
            let failure = didTimeOut.isSet ? McpTestError.timedOut(seconds: timeout.wholeSeconds) : error
            return .failure(message: Self.message(for: failure), standardErrorTail: tail)
        }
    }

    private static func message(for error: any Error) -> String {
        if let known = error as? McpTestError { return known.message }
        if error is CancellationError { return McpTestError.closed.message }
        return error.localizedDescription
    }
}

final class TimeoutFlag: Sendable {
    private enum Outcome {
        case pending
        case finished
        case expired
    }

    private let state = Mutex(Outcome.pending)

    var isSet: Bool { state.withLock { $0 == .expired } }

    func expire() -> Bool {
        state.withLock { outcome in
            guard outcome == .pending else { return false }
            outcome = .expired
            return true
        }
    }

    func finish() {
        state.withLock { outcome in
            if outcome == .pending { outcome = .finished }
        }
    }
}
