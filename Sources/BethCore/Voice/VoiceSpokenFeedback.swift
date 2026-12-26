import Foundation

public struct VoiceSpokenFeedback: Sendable {
    private var hasSpoken = false
    private var askedAt: Date?
    private var askedInUtterance: Int?

    public init() {}

    public mutating func begin() {
        hasSpoken = false
    }

    public mutating func notice(_ text: String) -> String {
        hasSpoken = true
        return text
    }

    public mutating func confirmation(_ card: VoiceConfirmation) -> String? {
        guard card.createdAt != askedAt || card.utterance != askedInUtterance else { return nil }
        askedAt = card.createdAt
        askedInUtterance = card.utterance
        hasSpoken = true
        return "\(card.effect) Say confirm or cancel."
    }

    public mutating func finished(_ matched: String?) -> String? {
        guard !hasSpoken, let matched else { return nil }
        hasSpoken = true
        return matched
    }
}
