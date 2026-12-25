import AVFoundation
import BethCore
import CoreMedia
import Speech

actor SpeechAnalyzerCapture: ContinuousSpeechCapturing {
    private struct Active {
        let analyzer: SpeechAnalyzer
        let tap: MicrophoneTap
        let audio: AsyncStream<AnalyzerInput>.Continuation
        let events: AsyncStream<VoiceCaptureEvent>.Continuation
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
        try? await active?.analyzer.finalize(through: nil)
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
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let (audioStream, audio) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let (events, eventContinuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        if !contextualStrings.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = contextualStrings
            try? await analyzer.setContext(context)
        }
        do {
            try await analyzer.start(inputSequence: audioStream)
        } catch {
            throw .failed("Speech recognition could not be started.")
        }
        Task {
            do {
                for try await result in transcriber.results {
                    let text = String(result.text.characters)
                    eventContinuation.yield(.transcript(text, isFinal: result.isFinal, audio: Self.speechRange(of: result)))
                }
            } catch {
                eventContinuation.yield(.ended(.failed("Speech recognition stopped. Try again.")))
            }
            eventContinuation.finish()
        }
        let tap = MicrophoneTap()
        let converters = ConverterCache(target: format)
        do {
            try tap.start(
                MicrophoneHandlers(
                    buffer: { buffer in
                        eventContinuation.yield(.level(MicrophoneTap.level(of: buffer)))
                        guard let converted = converters.convert(buffer) else { return }
                        audio.yield(AnalyzerInput(buffer: converted))
                        eventContinuation.yield(.position(converters.position))
                    },
                    failure: { eventContinuation.yield(.ended($0)) }))
        } catch {
            audio.finish()
            eventContinuation.finish()
            await analyzer.cancelAndFinishNow()
            throw error
        }
        active = Active(analyzer: analyzer, tap: tap, audio: audio, events: eventContinuation)
        return events
    }

    private static func speechRange(of result: SpeechTranscriber.Result) -> VoiceAudioRange {
        let words = result.text.runs.compactMap(\.audioTimeRange)
        let start = words.map(\.start).min() ?? result.range.start
        let end = words.map(\.end).max() ?? result.range.end
        return VoiceAudioRange(start: .seconds(start.seconds), end: .seconds(end.seconds))
    }

    func stop() async {
        guard let current = active else { return }
        active = nil
        current.tap.stop()
        current.audio.finish()
        do {
            try await current.analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            await current.analyzer.cancelAndFinishNow()
            current.events.finish()
        }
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
    private(set) var position: Duration = .zero

    init(target: AVAudioFormat) {
        self.target = target
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter == nil || source != buffer.format {
            source = buffer.format
            converter = BufferConverter(from: buffer.format, to: target)
        }
        guard let converted = converter?.convert(buffer) else { return nil }
        position += .seconds(Double(converted.frameLength) / target.sampleRate)
        return converted
    }
}
