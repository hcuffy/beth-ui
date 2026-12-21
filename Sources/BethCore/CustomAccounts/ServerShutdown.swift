import Foundation

enum BoundedWait {
    static func finishes(within limit: Duration, _ operation: @escaping @Sendable () async -> Void) async -> Bool {
        let (outcomes, continuation) = AsyncStream.makeStream(of: Bool.self)
        Task {
            await operation()
            continuation.yield(true)
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            continuation.yield(false)
        }
        defer { timer.cancel() }
        var iterator = outcomes.makeAsyncIterator()
        return await iterator.next() ?? false
    }
}

public struct ServerShutdown: Sendable {
    private static let terminationGrace: Duration = .milliseconds(300)

    private let children: McpChildProcesses
    private let limit: Duration

    public init() {
        self.init(children: .shared, limit: .milliseconds(2500))
    }

    init(children: McpChildProcesses, limit: Duration) {
        self.children = children
        self.limit = limit
    }

    public func run(_ operation: @escaping @MainActor @Sendable () async -> Void) async {
        _ = await BoundedWait.finishes(within: limit) { await operation() }
        await stopRemainingChildren()
    }

    private func stopRemainingChildren() async {
        guard !children.isEmpty else { return }
        children.signalAll(SIGTERM)
        let deadline = ContinuousClock.now + Self.terminationGrace
        while !children.isEmpty, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        children.signalAll(SIGKILL)
    }
}
