import BethCore
import Foundation
import Observation

@MainActor
@Observable
final class VoiceConfirmationController {
    let store = VoiceConfirmationStore()
    @ObservationIgnored private(set) var utterance = 0
    @ObservationIgnored private var perform: (@MainActor () -> Void)?
    @ObservationIgnored private var undoLast: (@MainActor () -> Void)?
    @ObservationIgnored private var expiry: Task<Void, Never>?

    var card: VoiceConfirmation? {
        guard let pending = store.pending else { return nil }
        if case .agentReply = pending.subject { return nil }
        return pending
    }

    var isPending: Bool { store.pending != nil }

    func beginUtterance() {
        utterance += 1
    }

    func ask(_ subject: VoiceConfirmation.Subject, effect: String, perform: @escaping @MainActor () -> Void) {
        self.perform = perform
        store.request(subject, effect: effect, utterance: utterance)
        VoiceAnnouncer.announce("\(effect) Say confirm or cancel.")
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(VoiceConfirmation.lifetime))
            guard !Task.isCancelled else { return }
            self?.store.discardIfExpired()
        }
    }

    func confirm(_ input: VoiceConfirmation.Input) {
        guard store.take(input) != nil else { return }
        let action = perform
        clear()
        action?()
    }

    func cancel() {
        store.cancel()
        clear()
    }

    func cancelReply() {
        guard case .agentReply = store.pending?.subject else { return }
        cancel()
    }

    func rememberUndo(_ undo: @escaping @MainActor () -> Void) {
        undoLast = undo
    }

    func undo() -> Bool {
        guard let undo = undoLast else { return false }
        undoLast = nil
        undo()
        return true
    }

    func handle(_ control: VoiceAction) {
        switch control {
        case .confirm: confirm(.voice(utterance: utterance))
        case .cancel, .stopListening: cancel()
        default: break
        }
    }

    private func clear() {
        perform = nil
        expiry?.cancel()
        expiry = nil
    }
}
