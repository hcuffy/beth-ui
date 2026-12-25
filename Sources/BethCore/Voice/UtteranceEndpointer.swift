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
        finalizeRequestedAt = nil
        if startedAt == nil { startedAt = now }
    }

    public mutating func poll(at now: SuspendingClock.Instant) -> Step? {
        guard let startedAt, let changedAt else { return nil }
        let isQuiet = changedAt.duration(to: now) >= Self.silence
        let isCapped = startedAt.duration(to: now) >= Self.cap
        guard isQuiet || isCapped else { return nil }
        if isCapped, !isQuiet || !partial.isEmpty { return discard() }
        if !partial.isEmpty {
            guard let requestedAt = finalizeRequestedAt else {
                finalizeRequestedAt = now
                return .finalize
            }
            return requestedAt.duration(to: now) >= Self.finalizeGrace ? discard() : nil
        }
        let finalText = Self.joined(finalSegments)
        reset()
        return finalText.isEmpty ? .discard : .turn(finalText)
    }

    private mutating func discard() -> Step {
        reset()
        return .discard
    }

    public mutating func reset() {
        self = UtteranceEndpointer()
    }

    private static func joined(_ segments: [String]) -> String {
        segments.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
