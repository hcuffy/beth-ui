public struct VoiceClock: Sendable {
    public var now: @Sendable () -> SuspendingClock.Instant
    public var sleep: @Sendable () async throws -> Void

    public init(
        now: @escaping @Sendable () -> SuspendingClock.Instant = { SuspendingClock().now },
        sleep: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .milliseconds(100)) }
    ) {
        self.now = now
        self.sleep = sleep
    }
}

public struct VoiceSessionConfiguration: Sendable {
    public var language: SpeechLanguage
    public var clock: VoiceClock

    public init(language: SpeechLanguage, clock: VoiceClock = VoiceClock()) {
        self.language = language
        self.clock = clock
    }
}

public struct MicrophoneHeartbeat: Sendable {
    public static let timeout: Duration = .seconds(3)

    private var lastBeat: SuspendingClock.Instant

    public init(now: SuspendingClock.Instant) {
        lastBeat = now
    }

    public mutating func beat(at now: SuspendingClock.Instant) {
        lastBeat = now
    }

    public func isDead(at now: SuspendingClock.Instant) -> Bool {
        lastBeat.duration(to: now) >= Self.timeout
    }
}
