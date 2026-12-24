public enum BreakerDecision: Equatable, Sendable {
    case retry(after: Duration)
    case open
}

public struct CircuitBreaker: Sendable {
    private static let backoffLadder: [Duration] = [.seconds(30), .seconds(120), .seconds(300)]
    private static let transientFailureLimit = 5
    private static let probeInterval: Duration = .seconds(300)

    private var failureCount = 0
    private var transientFailureCount = 0
    private var isOpen = false
    private var isPermanent = false
    private var serverDelay: Duration = .zero

    public init() {}

    public var probeDelay: Duration? { isOpen && !isPermanent ? max(Self.probeInterval, serverDelay) : nil }

    public mutating func recordSuccess() {
        failureCount = 0
        transientFailureCount = 0
        isOpen = false
        isPermanent = false
        serverDelay = .zero
    }

    public mutating func recordFailure(_ kind: FailureKind) -> BreakerDecision {
        if kind == .permanent { isPermanent = true }
        if case .rateLimited(let seconds) = kind { serverDelay = .seconds(seconds ?? 0) } else { serverDelay = .zero }
        guard !isOpen else { return .open }
        failureCount = min(failureCount + 1, Self.backoffLadder.count)
        let step = Self.backoffLadder[failureCount - 1]
        switch kind {
        case .permanent:
            isOpen = true
        case .rateLimited(let seconds):
            guard let seconds, seconds > 0 else { return .retry(after: step) }
            return .retry(after: .seconds(seconds))
        case .transient:
            transientFailureCount += 1
            isOpen = transientFailureCount >= Self.transientFailureLimit
        }
        return isOpen ? .open : .retry(after: step)
    }
}
