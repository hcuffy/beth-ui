import AVFoundation
import BethCore
import Speech

actor SpeechAnalyzerCapture: ContinuousSpeechCapturing {
    private struct Active {
        let tap: MicrophoneTap
        let recognition: SegmentedRecognition<SpeechSegment>
    }

    private var active: Active?

    static func supports(_ language: SpeechLanguage) async -> Bool {
        guard SpeechTranscriber.isAvailable else { return false }
        return await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language.localeIdentifier)) != nil
    }

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        try await start(language: language, contextualStrings: [])
    }

    func finalize() async {
        await active?.recognition.rotate()
    }

    func start(language: SpeechLanguage, contextualStrings: [String]) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        guard SpeechTranscriber.isAvailable else { throw .onDeviceUnavailable(language) }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language.localeIdentifier)) else {
            throw .languageUnsupported(language)
        }
        let transcriber = SpeechTranscriber(
            locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])
        let installed = await SpeechTranscriber.installedLocales.map(\.identifier)
        guard VoiceLocale.isInstalled(locale.identifier, in: installed) else { throw .modelNotInstalled(language) }
        _ = try? await AssetInventory.reserve(locale: locale)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw .onDeviceUnavailable(language)
        }
        await stop()
        let (events, eventContinuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        let setup = SpeechSegmentSetup(locale: locale, format: format, contextualStrings: contextualStrings)
        let recognition = SegmentedRecognition(output: eventContinuation) { try await SpeechSegment.open(setup) }
        do {
            try await recognition.start()
        } catch {
            throw .failed("Speech recognition could not be started.")
        }
        let tap = MicrophoneTap()
        let converters = ConverterCache(target: format)
        do {
            try tap.start(
                MicrophoneHandlers(
                    buffer: { buffer in
                        eventContinuation.yield(.level(MicrophoneTap.level(of: buffer)))
                        guard let converted = converters.convert(buffer) else { return }
                        recognition.send(converted)
                    },
                    failure: { eventContinuation.yield(.ended($0)) }))
        } catch {
            await recognition.stop()
            throw error
        }
        active = Active(tap: tap, recognition: recognition)
        return events
    }

    func stop() async {
        guard let current = active else { return }
        active = nil
        current.tap.stop()
        await current.recognition.stop()
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language.localeIdentifier)) else {
            throw .languageUnsupported(language)
        }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
        } catch {
            throw .failed("The speech model could not be installed. Check the network connection and try again.")
        }
    }
}

final class ConverterCache: @unchecked Sendable {
    private let target: AVAudioFormat
    private var converter: BufferConverter?
    private var source: AVAudioFormat?

    init(target: AVAudioFormat) {
        self.target = target
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter == nil || source != buffer.format {
            source = buffer.format
            converter = BufferConverter(from: buffer.format, to: target)
        }
        return converter?.convert(buffer)
    }
}
