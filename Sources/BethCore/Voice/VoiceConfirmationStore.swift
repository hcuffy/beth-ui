import Foundation
import Observation

@MainActor
@Observable
public final class VoiceConfirmationStore {
    public private(set) var pending: VoiceConfirmation?
    @ObservationIgnored private let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    public func request(_ subject: VoiceConfirmation.Subject, effect: String, utterance: Int) {
        pending = VoiceConfirmation(subject: subject, effect: effect, utterance: utterance, createdAt: now())
    }

    public func take(_ input: VoiceConfirmation.Input) -> VoiceConfirmation.Subject? {
        discardIfExpired()
        guard let current = pending, current.accepts(input, at: now()) else { return nil }
        pending = nil
        return current.subject
    }

    public func cancel() {
        pending = nil
    }

    public func discardIfExpired() {
        if pending?.isExpired(at: now()) == true { pending = nil }
    }
}
