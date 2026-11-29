import Foundation

struct AcceptBackoff {
    static let initialDelay: TimeInterval = 0.05
    static let maximumDelay: TimeInterval = 1

    private(set) var delay: TimeInterval = 0
    private(set) var failureCount = 0

    mutating func recordFailure() {
        failureCount += 1
        delay = delay == 0 ? Self.initialDelay : min(delay * 2, Self.maximumDelay)
    }

    mutating func reset() {
        delay = 0
        failureCount = 0
    }
}
