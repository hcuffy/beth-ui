import BethCore

actor SpeechCaptureRouter: SpeechCapturing {
    private let analyzer = SpeechAnalyzerCapture()
    private let recognizer = OnDeviceRecognizerCapture()
    private var current: (any SpeechCapturing)?

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        await stop()
        do {
            let events = try await analyzer.start(language: language)
            current = analyzer
            return events
        } catch {
            guard error == .languageUnsupported(language) || error == .onDeviceUnavailable(language) else { throw error }
        }
        let events = try await recognizer.start(language: language)
        current = recognizer
        return events
    }

    func stop() async {
        guard let active = current else { return }
        current = nil
        await active.stop()
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {
        if await SpeechAnalyzerCapture.supports(language) {
            try await analyzer.installModel(for: language)
        } else {
            try await recognizer.installModel(for: language)
        }
    }
}
