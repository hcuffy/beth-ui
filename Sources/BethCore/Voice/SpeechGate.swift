public struct SpeechGate: Sendable {
    public static let tail: Duration = .milliseconds(300)

    private var outstanding = 0
    private var opensAt: SuspendingClock.Instant?
    public private(set) var isClosed = false

    public init() {}

    public mutating func began() {
        outstanding += 1
        opensAt = nil
        isClosed = true
    }

    public mutating func ended(at now: SuspendingClock.Instant) {
        guard outstanding > 0 else { return }
        outstanding -= 1
        guard outstanding == 0 else { return }
        opensAt = now.advanced(by: Self.tail)
    }

    public mutating func open(at now: SuspendingClock.Instant) -> Bool {
        guard let opensAt, now >= opensAt else { return false }
        self.opensAt = nil
        isClosed = false
        return true
    }
}
