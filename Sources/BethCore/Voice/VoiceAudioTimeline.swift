public struct VoiceAudioTimeline: Sendable {
    private var position: Duration = .zero
    private var boundary: Duration = .zero
    private var loudAt: SuspendingClock.Instant?
    public private(set) var isDraining = false

    public init() {}

    public mutating func advance(to position: Duration) {
        self.position = position
    }

    public mutating func hear(level: Double, at now: SuspendingClock.Instant) {
        if level >= UtteranceEndpointer.speechLevel { loudAt = now }
    }

    public mutating func startDraining(at now: SuspendingClock.Instant) {
        loudAt = now
        isDraining = true
    }

    public mutating func markBoundary(at now: SuspendingClock.Instant) -> Bool {
        isDraining = !isQuiet(at: now)
        if !isDraining { boundary = position }
        return !isDraining
    }

    public mutating func finishDraining(at now: SuspendingClock.Instant) -> Bool {
        isDraining && markBoundary(at: now)
    }

    public func admitted(_ text: String, isFinal: Bool, audio: VoiceAudioRange?) -> String? {
        guard !isDraining else { return nil }
        guard let audio else { return text }
        guard audio.end > boundary else { return nil }
        return isFinal && audio.start < boundary ? "" : text
    }

    private func isQuiet(at now: SuspendingClock.Instant) -> Bool {
        guard let loudAt else { return true }
        return loudAt.duration(to: now) >= UtteranceEndpointer.silence
    }
}
