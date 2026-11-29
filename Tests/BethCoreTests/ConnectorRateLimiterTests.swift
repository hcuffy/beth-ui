import Foundation
import Synchronization
import Testing

@testable import BethCore

struct ConnectorRateLimiterTests {
    private final class Clock: Sendable {
        let seconds = Mutex(0.0)

        func advance(_ delta: Double) { seconds.withLock { $0 += delta } }
    }

    @Test func allowsTenPerSecondThenLimits() {
        let clock = Clock()
        let limiter = ConnectorRateLimiter { clock.seconds.withLock { $0 } }
        for _ in 0..<10 { #expect(limiter.check() == .allowed) }
        #expect(limiter.check() == .limited(retryAfterSeconds: 1))
        clock.advance(0.5)
        for _ in 0..<5 { #expect(limiter.check() == .allowed) }
        #expect(limiter.check() != .allowed)
    }

    @Test func limitsToSixtyPerMinute() {
        let clock = Clock()
        let limiter = ConnectorRateLimiter { clock.seconds.withLock { $0 } }
        var allowed = 0
        for _ in 0..<12 {
            for _ in 0..<10 where limiter.check() == .allowed { allowed += 1 }
            clock.advance(1)
        }
        #expect(allowed < 80)
        #expect(allowed >= 60)
        for _ in 0..<10 { _ = limiter.check() }
        guard case .limited(let seconds) = limiter.check() else { Issue.record("expected a limit"); return }
        #expect(seconds >= 1)
    }

    @Test func recoversAfterTheWait() {
        let clock = Clock()
        let limiter = ConnectorRateLimiter { clock.seconds.withLock { $0 } }
        for _ in 0..<10 { _ = limiter.check() }
        #expect(limiter.check() != .allowed)
        clock.advance(2)
        #expect(limiter.check() == .allowed)
    }
}
