import AVFoundation
import BethCore

@MainActor
final class SpokenAlertSpeaker {
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ phrase: String, language: SpeechLanguage) {
        let utterance = AVSpeechUtterance(string: phrase)
        utterance.voice = AVSpeechSynthesisVoice(language: language.localeIdentifier)
        synthesizer.speak(utterance)
    }
}
