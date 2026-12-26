import BethCore

extension VoiceControlCoordinator {
    func speakNotice(_ text: String) {
        speak(feedback.notice(text))
    }

    func speak(_ phrase: String?) {
        let voice = VoiceCoordinator.shared
        let isHearingKey = voice.isKeyHeld || voice.session.phase.isCapturing
        guard let phrase, mode.isOn, settings?.preferences.voiceControl.speaksFeedback == true, !isHearingKey else { return }
        speaker.speak(phrase, language: .english)
    }

    func runDirect(_ action: VoiceAction, for utterance: VoiceUtterance) {
        guard let problem = perform(action) else {
            finish(utterance, matched: PaletteEntryBuilder.clean(utterance.text))
            return
        }
        mode.noteUnmatched(problem)
        VoiceAnnouncer.announce(problem)
        speakNotice(problem)
        mode.session.finishDeciding(utterance.number, needsConfirmation: VoiceCoordinator.shared.confirmations.isPending)
    }

    private func perform(_ action: VoiceAction) -> String? {
        switch action {
        case .scroll(let scroll):
            let didScroll = VoiceScroller.scroll(scroll, prefersTopmost: appModel?.isPaletteVisible == true)
            return didScroll ? nil : VoiceScroller.nothingToScroll
        case .typeText(let text):
            let isBlocked = VoiceCoordinator.shared.confirmations.isPending || surroundings.isModalOpen
            return VoiceTyping.type(text, isBlocked: isBlocked)
        default:
            return nil
        }
    }
}
