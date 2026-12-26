public struct SpeechGate: Sendable {
    public static let tail: Duration = .milliseconds(300)

    private var speaking: Set<ObjectIdentifier> = []
    private var opensAt: SuspendingClock.Instant?
    public private(set) var isClosed = false

    public init() {}

    public mutating func began(_ utterance: ObjectIdentifier) {
        speaking.insert(utterance)
        opensAt = nil
        isClosed = true
    }

    public mutating func ended(_ utterance: ObjectIdentifier, at now: SuspendingClock.Instant) {
        guard speaking.remove(utterance) != nil, speaking.isEmpty else { return }
        opensAt = now.advanced(by: Self.tail)
    }

    public mutating func open(at now: SuspendingClock.Instant) -> Bool {
        guard let opensAt, now >= opensAt else { return false }
        self.opensAt = nil
        isClosed = false
        return true
    }
}
