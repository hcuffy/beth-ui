import Synchronization
import Testing

@testable import BethCore

private final class StuckSegment: RecognitionSegment {
    let events: AsyncStream<VoiceCaptureEvent>
    private let continuation: AsyncStream<VoiceCaptureEvent>.Continuation

    init() {
        (events, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
    }

    func append(_ buffer: String) -> Duration {
        continuation.yield(.transcript(buffer, isFinal: false))
        return .seconds(1)
    }

    func finish() async throws {
        try await Task.sleep(for: .seconds(3600))
    }

    func abort() async {}
}

private final class StuckCapture: SpeechCapturing {
    let recognition = Mutex<SegmentedRecognition<StuckSegment>?>(nil)

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        let (events, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        let created = SegmentedRecognition(output: continuation, drainTimeout: .milliseconds(100)) { StuckSegment() }
        do { try await created.start() } catch { throw .noMicrophone }
        recognition.withLock { $0 = created }
        return events
    }

    func send(_ words: String) {
        recognition.withLock { $0 }?.send(words)
    }

    func stop() async {
        await recognition.withLock { $0 }?.stop()
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {}
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct VoiceSessionDrainTimeoutTests {
    @Test func aDrainTimeoutNeverDeliversTheHalfHeardWords() async {
        let capture = StuckCapture()
        let voice = VoiceSession(
            permissions: GrantedVoicePermissions(), capture: capture,
            configuration: VoiceSessionConfiguration(language: .english, clock: FakeClock().voiceClock))
        voice.press()
        await voice.waitUntilSettled()
        capture.send("close the tab")
        #expect(await waitUntil { voice.transcript == "close the tab" })
        voice.release()
        await voice.waitUntilSettled()
        #expect(voice.phase == .failed("Speech recognition stopped. Try again."))
        #expect(voice.transcript.isEmpty)
    }
}
