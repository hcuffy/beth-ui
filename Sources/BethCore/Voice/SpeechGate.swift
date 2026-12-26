public struct SpeechGate: Sendable {
    public static let tail: Duration = .milliseconds(300)

    private var speakers: Set<String> = []
    private var opensAt: SuspendingClock.Instant?
    public private(set) var isClosed = false

    public init() {}

    public mutating func began(_ speaker: String) {
        speakers.insert(speaker)
        opensAt = nil
        isClosed = true
    }

    public mutating func ended(_ speaker: String, at now: SuspendingClock.Instant) {
        guard speakers.remove(speaker) != nil, speakers.isEmpty else { return }
        opensAt = now.advanced(by: Self.tail)
    }

    public mutating func open(at now: SuspendingClock.Instant) -> Bool {
        guard let opensAt, now >= opensAt else { return false }
        self.opensAt = nil
        isClosed = false
        return true
    }
}
