public struct VoiceSpokenFeedback: Sendable {
    private var hasSpoken = false

    public init() {}

    public mutating func begin() {
        hasSpoken = false
    }

    public mutating func notice(_ text: String) -> String {
        hasSpoken = true
        return text
    }

    public mutating func confirmation(_ effect: String) -> String {
        hasSpoken = true
        return "\(effect) Say confirm or cancel."
    }

    public mutating func finished(_ matched: String?) -> String? {
        guard !hasSpoken else { return nil }
        hasSpoken = true
        return matched ?? "No command matched."
    }
}
