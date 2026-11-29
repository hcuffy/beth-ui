import Foundation
import Synchronization

public enum ConnectorRateDecision: Equatable, Sendable {
    case allowed
    case limited(retryAfterSeconds: Int)
}

public final class ConnectorRateLimiter: Sendable {
    private struct Bucket {
        var capacity: Double
        var refillPerSecond: Double
        var tokens: Double
        var updated: TimeInterval
    }

    private let buckets: Mutex<[Bucket]>
    private let now: @Sendable () -> TimeInterval

    public static func unauthenticated(now: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) -> Self {
        Self(
            perSecond: ConnectorLimits.unauthenticatedRequestsPerSecond, perMinute: ConnectorLimits.unauthenticatedRequestsPerMinute, now: now)
    }

    public init(
        perSecond requestsPerSecond: Int = ConnectorLimits.requestsPerSecond, perMinute requestsPerMinute: Int = ConnectorLimits.requestsPerMinute,
        now: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.now = now
        let start = now()
        let perSecond = Double(requestsPerSecond)
        let perMinute = Double(requestsPerMinute)
        buckets = Mutex([
            Bucket(capacity: perSecond, refillPerSecond: perSecond, tokens: perSecond, updated: start),
            Bucket(capacity: perMinute, refillPerSecond: perMinute / 60, tokens: perMinute, updated: start),
        ])
    }

    public func check() -> ConnectorRateDecision {
        let current = now()
        return buckets.withLock { state in
            for index in state.indices {
                let elapsed = max(0, current - state[index].updated)
                state[index].tokens = min(state[index].capacity, state[index].tokens + elapsed * state[index].refillPerSecond)
                state[index].updated = current
            }
            let wait = state.filter { $0.tokens < 1 }.map { (1 - $0.tokens) / $0.refillPerSecond }.max()
            if let wait { return .limited(retryAfterSeconds: max(1, Int(wait.rounded(.up)))) }
            for index in state.indices { state[index].tokens -= 1 }
            return .allowed
        }
    }
}
