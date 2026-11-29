import Foundation

public actor AsyncSemaphore {
    public static let gitCommandLimit = 8
    public static let git = AsyncSemaphore(limit: gitCommandLimit)

    private var availablePermits: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(limit: Int) {
        availablePermits = max(1, limit)
    }

    public func withPermit<Value: Sendable>(_ operation: @Sendable () async throws -> Value) async throws -> Value {
        await acquire()
        do {
            let value = try await operation()
            release()
            return value
        } catch {
            release()
            throw error
        }
    }

    private func acquire() async {
        if availablePermits > 0 {
            availablePermits -= 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func release() {
        if waiters.isEmpty {
            availablePermits += 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}
