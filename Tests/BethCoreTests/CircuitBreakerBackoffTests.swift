import Testing

@testable import BethCore

struct CircuitBreakerBackoffTests {
    @Test func transientFailuresClimbTheLadderThenOpen() {
        var breaker = CircuitBreaker()
        let decisions = (1...6).map { _ in breaker.recordFailure(.transient) }
        #expect(
            decisions == [
                .retry(after: .seconds(30)), .retry(after: .seconds(120)), .retry(after: .seconds(600)), .retry(after: .seconds(1800)),
                .open, .open,
            ])
    }

    @Test func successResetsTheCountAndCloses() {
        var breaker = CircuitBreaker()
        #expect(breaker.recordFailure(.permanent) == .open)
        breaker.recordSuccess()
        #expect(breaker.recordFailure(.transient) == .retry(after: .seconds(30)))
    }

    @Test func permanentFailureOpensImmediately() {
        var breaker = CircuitBreaker()
        #expect(breaker.recordFailure(.permanent) == .open)
        #expect(breaker.recordFailure(.transient) == .open)
    }

    @Test func rateLimitHonorsPositiveSeconds() {
        var breaker = CircuitBreaker()
        #expect(breaker.recordFailure(.rateLimited(seconds: 7)) == .retry(after: .seconds(7)))
    }

    @Test(arguments: [nil, 0, -5])
    func rateLimitWithoutUsableSecondsUsesTheLadder(seconds: Int?) {
        var breaker = CircuitBreaker()
        #expect(breaker.recordFailure(.rateLimited(seconds: seconds)) == .retry(after: .seconds(30)))
        #expect(breaker.recordFailure(.rateLimited(seconds: seconds)) == .retry(after: .seconds(120)))
    }

    @Test func rateLimitsAloneNeverOpen() {
        var breaker = CircuitBreaker()
        let decisions = (1...10).map { _ in breaker.recordFailure(.rateLimited(seconds: nil)) }
        #expect(decisions.last == .retry(after: .seconds(1800)))
        #expect(!decisions.contains(.open))
    }
}
