import AVFoundation
import BethCore

@MainActor
final class SpokenAlertSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private let gateName = UUID().uuidString

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ phrase: String, language: SpeechLanguage) {
        let utterance = AVSpeechUtterance(string: phrase)
        utterance.voice = AVSpeechSynthesisVoice(language: language.localeIdentifier)
        VoiceControlCoordinator.shared.mode.speechBegan(gateName)
        synthesizer.speak(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finished() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finished() }
    }

    private func finished() {
        guard !synthesizer.isSpeaking else { return }
        VoiceControlCoordinator.shared.mode.speechEnded(gateName)
    }
}
