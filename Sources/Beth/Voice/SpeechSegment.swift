import AVFoundation
import BethCore
import CoreMedia
import Speech

struct SpeechSegmentSetup: Sendable {
    let locale: Locale
    let format: AVAudioFormat
    let contextualStrings: [String]
}

struct SpeechSegment: Sendable {
    let analyzer: SpeechAnalyzer
    let reader: Task<Void, Never>

    static func open(_ setup: SpeechSegmentSetup, feed: SpeechAudioFeed, after previous: SpeechSegment?) async throws -> SpeechSegment? {
        let transcriber = SpeechTranscriber(
            locale: setup.locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        if !setup.contextualStrings.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = setup.contextualStrings
            try? await analyzer.setContext(context)
        }
        let (audio, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
        try await analyzer.start(inputSequence: audio)
        guard let slot = feed.route(to: input) else {
            await analyzer.cancelAndFinishNow()
            return nil
        }
        let events = feed.events
        let reader = Task {
            await previous?.reader.value
            do {
                for try await result in transcriber.results {
                    let range = speechRange(of: result, offset: slot.offset)
                    events.yield(.transcript(String(result.text.characters), isFinal: result.isFinal, audio: range))
                }
            } catch {
                events.yield(.ended(.failed("Speech recognition stopped. Try again.")))
            }
            if feed.isCurrent(slot) { events.finish() }
        }
        return SpeechSegment(analyzer: analyzer, reader: reader)
    }

    func close(reportingTo feed: SpeechAudioFeed) async {
        do {
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            await analyzer.cancelAndFinishNow()
            feed.events.yield(.ended(.failed("Speech recognition stopped. Try again.")))
        }
    }

    private static func speechRange(of result: SpeechTranscriber.Result, offset: Duration) -> VoiceAudioRange {
        let words = result.text.runs.filter { run in result.text[run.range].characters.contains { $0.isLetter || $0.isNumber } }
            .compactMap(\.audioTimeRange)
        let start = words.compactMap { duration($0.start) }.min() ?? duration(result.range.start) ?? .zero
        let end = words.compactMap { duration($0.end) }.max() ?? duration(result.range.end) ?? .zero
        return VoiceAudioRange(start: offset + start, end: offset + end)
    }

    private static func duration(_ time: CMTime) -> Duration? {
        time.seconds.isFinite ? .seconds(time.seconds) : nil
    }
}

struct SpeechAudioSlot: Sendable {
    let number: Int
    let offset: Duration
}

final class SpeechAudioFeed: @unchecked Sendable {
    let events: AsyncStream<VoiceCaptureEvent>.Continuation
    private let lock = NSLock()
    private let sampleRate: Double
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var position: Duration = .zero
    private var number = 0
    private var isFinished = false

    init(sampleRate: Double, events: AsyncStream<VoiceCaptureEvent>.Continuation) {
        self.sampleRate = sampleRate
        self.events = events
    }

    func send(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            input?.yield(AnalyzerInput(buffer: buffer))
            position += .seconds(Double(buffer.frameLength) / sampleRate)
            events.yield(.position(position))
        }
    }

    func route(to next: AsyncStream<AnalyzerInput>.Continuation) -> SpeechAudioSlot? {
        lock.withLock {
            guard !isFinished else { return nil }
            input?.finish()
            input = next
            number += 1
            return SpeechAudioSlot(number: number, offset: position)
        }
    }

    func isCurrent(_ slot: SpeechAudioSlot) -> Bool {
        lock.withLock { !isFinished && slot.number == number }
    }

    func finish() {
        lock.withLock {
            isFinished = true
            input?.finish()
            input = nil
        }
    }
}
