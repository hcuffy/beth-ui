import AVFoundation
import BethCore

private final class NumberedUtterance: AVSpeechUtterance, @unchecked Sendable {
    let number: Int

    init(_ phrase: String, number: Int) {
        self.number = number
        super.init(string: phrase)
    }

    required init?(coder: NSCoder) { nil }
}

@MainActor
final class SpokenAlertSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ phrase: String, language: SpeechLanguage) {
        let utterance = NumberedUtterance(phrase, number: VoiceControlCoordinator.shared.mode.speechBegan())
        utterance.voice = AVSpeechSynthesisVoice(language: language.localeIdentifier)
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard let number = (utterance as? NumberedUtterance)?.number else { return }
        Task { @MainActor in self.finished(number) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        guard let number = (utterance as? NumberedUtterance)?.number else { return }
        Task { @MainActor in self.finished(number) }
    }

    private func finished(_ number: Int) {
        VoiceControlCoordinator.shared.mode.speechEnded(number)
    }
}
