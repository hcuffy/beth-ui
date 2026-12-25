import AVFoundation
import BethCore
import Speech

private struct RequestBox: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
}

actor OnDeviceRecognizerCapture: SpeechCapturing {
    private struct Active {
        let tap: MicrophoneTap
        let request: SFSpeechAudioBufferRecognitionRequest
        let events: AsyncStream<VoiceCaptureEvent>.Continuation
    }

    private static let finishGrace: Duration = .seconds(3)
    private var active: Active?

    static func supports(_ language: SpeechLanguage) -> Bool {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language.localeIdentifier)) else { return false }
        return recognizer.isAvailable && recognizer.supportsOnDeviceRecognition
    }

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        guard Self.supports(language), let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language.localeIdentifier)) else {
            throw .onDeviceUnavailable(language)
        }
        await stop()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        let (events, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        recognizer.recognitionTask(with: request) { result, error in
            if let result {
                continuation.yield(.transcript(result.bestTranscription.formattedString, isFinal: result.isFinal))
                if result.isFinal { continuation.finish() }
            } else if error != nil {
                continuation.yield(.ended(.failed("Speech recognition stopped. Try again.")))
                continuation.finish()
            }
        }
        let box = RequestBox(request: request)
        let tap = MicrophoneTap()
        do {
            try tap.start(
                MicrophoneHandlers(
                    buffer: { buffer in
                        continuation.yield(.level(MicrophoneTap.level(of: buffer)))
                        box.request.append(buffer)
                    },
                    failure: { continuation.yield(.ended($0)) }))
        } catch {
            continuation.finish()
            throw error
        }
        active = Active(tap: tap, request: request, events: continuation)
        return events
    }

    func stop() async {
        guard let current = active else { return }
        active = nil
        current.tap.stop()
        current.request.endAudio()
        let events = current.events
        Task {
            try? await Task.sleep(for: Self.finishGrace)
            events.finish()
        }
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {
        throw .failed("Turn on dictation for \(language.title) in System Settings → Keyboard → Dictation, then try again.")
    }
}
