import Foundation
import Observation

@MainActor
@Observable
public final class VoiceConfirmationStore {
    public private(set) var pending: VoiceConfirmation?
    @ObservationIgnored public var isHandsFree = false
    @ObservationIgnored private var hasClaimedKeyFocus = false
    @ObservationIgnored private let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    public var card: VoiceConfirmation? {
        guard let pending else { return nil }
        if case .agentReply = pending.subject { return nil }
        return pending
    }

    public func request(_ subject: VoiceConfirmation.Subject, effect: String, utterance: Int) {
        hasClaimedKeyFocus = false
        pending = VoiceConfirmation(subject: subject, effect: effect, utterance: utterance, createdAt: now())
    }

    public func take(_ input: VoiceConfirmation.Input) -> VoiceConfirmation.Subject? {
        discardIfExpired()
        guard let current = pending, current.accepts(input, at: now()) else { return nil }
        pending = nil
        return current.subject
    }

    public func claimKeyFocus() -> Bool {
        guard pending != nil, !hasClaimedKeyFocus else { return false }
        hasClaimedKeyFocus = true
        return true
    }

    public func markKeyFocus() {
        pending?.keyedAt = now()
    }

    public func cancel() {
        pending = nil
    }

    public func discardIfExpired() {
        if pending?.isExpired(at: now()) == true { pending = nil }
    }
}
