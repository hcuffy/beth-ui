import BethCore
import Foundation
import Observation

@MainActor
@Observable
final class VoiceConfirmationController {
    let store = VoiceConfirmationStore()
    @ObservationIgnored private(set) var utterance = 0
    let lastAction = LastActionUndo()
    @ObservationIgnored private var expiry: Task<Void, Never>?

    var card: VoiceConfirmation? { store.card }

    var canUndo: Bool { lastAction.canUndo }

    var isPending: Bool { store.pending != nil }

    func beginUtterance() {
        utterance += 1
    }

    func ask(_ subject: VoiceConfirmation.Subject, effect: String, handlers: VoiceConfirmationHandlers) {
        store.request(subject, effect: effect, utterance: utterance)
        store.attach(handlers)
        VoiceAnnouncer.announce("\(effect) Say confirm or cancel.")
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(VoiceConfirmation.lifetime))
            guard !Task.isCancelled else { return }
            self?.store.discardIfExpired()
        }
    }

    func confirm(_ input: VoiceConfirmation.Input) {
        guard let action = store.confirm(input) else { return }
        VoiceControlCoordinator.shared.speaker.stop()
        stopExpiry()
        action()
    }

    func cancel() {
        if isPending { VoiceControlCoordinator.shared.speaker.stop() }
        store.cancel()
        stopExpiry()
    }

    func cancelReply() {
        guard case .agentReply = store.pending?.subject else { return }
        cancel()
    }

    func rememberUndo(_ undo: @escaping @MainActor () -> Void) {
        lastAction.remember(
            UndoableAction(revert: {
                undo()
                return nil
            }))
    }

    func undo() -> Bool {
        guard let result = lastAction.undo() else { return false }
        if let problem = result.problem {
            VoiceCoordinator.shared.announce(problem)
        } else if let selectedId = result.selectedId {
            VoiceCoordinator.shared.selectInbox(selectedId)
        }
        return true
    }

    func handle(_ control: VoiceAction) {
        switch control {
        case .confirm: confirm(.voice(utterance: utterance))
        case .cancel, .stopListening:
            if isPending { VoiceControlCoordinator.shared.speaker.stop() }
            let dismissal = store.dismiss()
            stopExpiry()
            dismissal?()
        default: break
        }
    }

    private func stopExpiry() {
        expiry?.cancel()
        expiry = nil
    }
}
