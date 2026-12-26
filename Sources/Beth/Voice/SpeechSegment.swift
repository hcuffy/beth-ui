import AVFoundation
import BethCore
import CoreMedia
import Speech

struct SpeechSegmentSetup: Sendable {
    let locale: Locale
    let format: AVAudioFormat
    let contextualStrings: [String]
}

struct SpeechSegment: RecognitionSegment {
    let events: AsyncStream<VoiceCaptureEvent>
    private let analyzer: SpeechAnalyzer
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private let sampleRate: Double

    static func open(_ setup: SpeechSegmentSetup) async throws -> SpeechSegment {
        let transcriber = SpeechTranscriber(
            locale: setup.locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        if !setup.contextualStrings.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = setup.contextualStrings
            try? await analyzer.setContext(context)
        }
        let (audio, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let (events, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        try await analyzer.start(inputSequence: audio)
        let results = Task {
            do {
                for try await result in transcriber.results {
                    let text = String(result.text.characters)
                    continuation.yield(.transcript(text, isFinal: result.isFinal, audio: speechRange(of: result)))
                }
            } catch {
                continuation.yield(.ended(.failed("Speech recognition stopped. Try again.")))
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in results.cancel() }
        return SpeechSegment(events: events, analyzer: analyzer, input: input, sampleRate: setup.format.sampleRate)
    }

    func append(_ buffer: AVAudioPCMBuffer) -> Duration {
        input.yield(AnalyzerInput(buffer: buffer))
        return .seconds(Double(buffer.frameLength) / sampleRate)
    }

    func finish() async throws {
        input.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
    }

    func abort() async {
        input.finish()
        await analyzer.cancelAndFinishNow()
    }

    private static func speechRange(of result: SpeechTranscriber.Result) -> VoiceAudioRange {
        let words = result.text.runs.filter { run in result.text[run.range].characters.contains { $0.isLetter || $0.isNumber } }
            .compactMap(\.audioTimeRange)
        let start = words.compactMap { duration($0.start) }.min() ?? duration(result.range.start) ?? .zero
        let end = words.compactMap { duration($0.end) }.max() ?? duration(result.range.end) ?? .zero
        return VoiceAudioRange(start: start, end: end)
    }

    private static func duration(_ time: CMTime) -> Duration? {
        time.seconds.isFinite ? .seconds(time.seconds) : nil
    }
}
