import Foundation
import Observation

public struct VoiceConfirmationHandlers {
    public var perform: @MainActor () -> Void
    public var cancel: @MainActor () -> Void

    public init(perform: @escaping @MainActor () -> Void, cancel: @escaping @MainActor () -> Void = {}) {
        self.perform = perform
        self.cancel = cancel
    }
}

@MainActor
@Observable
public final class VoiceConfirmationStore {
    public private(set) var pending: VoiceConfirmation?
    @ObservationIgnored public var isHandsFree = false
    @ObservationIgnored private var hasClaimedKeyFocus = false
    @ObservationIgnored private var handlers: VoiceConfirmationHandlers?
    @ObservationIgnored private let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    public var card: VoiceConfirmation? { pending }

    public func request(_ subject: VoiceConfirmation.Subject, effect: String, utterance: Int) {
        hasClaimedKeyFocus = false
        handlers = nil
        pending = VoiceConfirmation(subject: subject, effect: effect, utterance: utterance, createdAt: now())
    }

    public func attach(_ handlers: VoiceConfirmationHandlers) {
        self.handlers = handlers
    }

    public func confirm(_ input: VoiceConfirmation.Input) -> (@MainActor () -> Void)? {
        let perform = handlers?.perform
        guard take(input) != nil else { return nil }
        return perform ?? {}
    }

    public func dismiss() -> (@MainActor () -> Void)? {
        discardIfExpired()
        let dismissal = handlers?.cancel
        cancel()
        return dismissal
    }

    public func take(_ input: VoiceConfirmation.Input) -> VoiceConfirmation.Subject? {
        discardIfExpired()
        guard let current = pending, current.accepts(input, at: now()) else { return nil }
        pending = nil
        handlers = nil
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
        handlers = nil
    }

    public func discardIfExpired() {
        if pending?.isExpired(at: now()) == true { cancel() }
    }
}
