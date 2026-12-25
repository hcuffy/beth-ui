public struct UtteranceEndpointer: Sendable {
    public enum Step: Equatable, Sendable {
        case finalize
        case turn(String)
        case discard
    }

    public static let silence: Duration = .milliseconds(700)
    public static let cap: Duration = .seconds(15)
    public static let finalizeGrace: Duration = .seconds(1)

    private var finalSegments: [String] = []
    private var partial = ""
    private var startedAt: SuspendingClock.Instant?
    private var changedAt: SuspendingClock.Instant?
    private var finalizeRequestedAt: SuspendingClock.Instant?

    public init() {}

    public var isHearing: Bool { startedAt != nil }

    public var text: String { Self.joined(finalSegments + [partial]) }

    public mutating func receive(_ segment: String, isFinal: Bool, at now: SuspendingClock.Instant) {
        let before = text
        let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        if isFinal {
            if !trimmed.isEmpty { finalSegments.append(trimmed) }
            partial = ""
        } else {
            partial = trimmed
        }
        guard text != before else { return }
        changedAt = now
        guard let startedAt else {
            self.startedAt = now
            return
        }
        if startedAt.duration(to: now) < Self.cap { finalizeRequestedAt = nil }
    }

    public mutating func poll(at now: SuspendingClock.Instant) -> Step? {
        guard let startedAt, let changedAt else { return nil }
        guard changedAt.duration(to: now) >= Self.silence || startedAt.duration(to: now) >= Self.cap else { return nil }
        if !partial.isEmpty {
            guard let requestedAt = finalizeRequestedAt else {
                finalizeRequestedAt = now
                return .finalize
            }
            guard requestedAt.duration(to: now) >= Self.finalizeGrace else { return nil }
        }
        let finalText = Self.joined(finalSegments)
        reset()
        return finalText.isEmpty ? .discard : .turn(finalText)
    }

    public mutating func reset() {
        self = UtteranceEndpointer()
    }

    private static func joined(_ segments: [String]) -> String {
        segments.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
