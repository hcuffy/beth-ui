import Foundation
import Observation

@MainActor
public final class VoiceCapsulePresenter {
    public struct Surface {
        public var handleReview: (String) -> Bool
        public var show: (_ takesKeyFocus: Bool) -> Void
        public var hide: () -> Void
        public var announce: (VoicePhase) -> Void

        public init(
            handleReview: @escaping (String) -> Bool, show: @escaping (Bool) -> Void, hide: @escaping () -> Void
        ) {
            self.handleReview = handleReview
            self.show = show
            self.hide = hide
            announce = { _ in }
        }
    }

    private let session: VoiceSession
    private let confirmations: VoiceConfirmationStore
    private let sleep: @Sendable () async throws -> Void
    private var surface: Surface?
    private var dismissTask: Task<Void, Never>?

    public init(
        session: VoiceSession, confirmations: VoiceConfirmationStore,
        sleep: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(5)) }
    ) {
        self.session = session
        self.confirmations = confirmations
        self.sleep = sleep
    }

    public func start(_ surface: Surface) {
        self.surface = surface
        trackPhase()
        trackConfirmation()
    }

    public func cancelAutoDismiss() {
        dismissTask?.cancel()
    }

    private func trackPhase() {
        withObservationTracking {
            _ = session.phase
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.trackPhase()
                self?.phaseChanged()
            }
        }
    }

    private func trackConfirmation() {
        withObservationTracking {
            _ = confirmations.pending
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.trackConfirmation()
                self?.confirmationChanged()
            }
        }
    }

    private func confirmationChanged() {
        if session.phase == .idle, confirmations.card == nil {
            surface?.hide()
        } else {
            show(isPhaseChange: false)
        }
    }

    private func phaseChanged() {
        dismissTask?.cancel()
        switch session.phase {
        case .idle where confirmations.card == nil:
            surface?.hide()
        case .review(let text) where surface?.handleReview(text) == true:
            break
        case .notice:
            show(isPhaseChange: true)
            dismissTask = Task { [weak self, sleep] in
                try? await sleep()
                guard !Task.isCancelled else { return }
                self?.session.dismiss()
            }
        default:
            show(isPhaseChange: true)
        }
        surface?.announce(session.phase)
    }

    private func show(isPhaseChange: Bool) {
        let takesKeyFocus: Bool
        if session.phase.isBusy || confirmations.isHandsFree {
            takesKeyFocus = false
        } else if confirmations.card != nil {
            takesKeyFocus = confirmations.claimKeyFocus()
        } else {
            takesKeyFocus = isPhaseChange
        }
        surface?.show(takesKeyFocus)
    }
}
