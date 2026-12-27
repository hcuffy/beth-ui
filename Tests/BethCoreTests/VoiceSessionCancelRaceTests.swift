import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class GatedCapture: SpeechCapturing {
    private let gate = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let startFailure: VoiceError?
    private let events = Mutex<AsyncStream<VoiceCaptureEvent>.Continuation?>(nil)
    let stopGate = Mutex<CheckedContinuation<Void, Never>?>(nil)
    let holdsStop: Bool
    let starts = Mutex(0)
    let stops = Mutex(0)

    private let holdsStart: Bool

    init(startFailure: VoiceError? = nil, holdsStart: Bool = true, holdsStop: Bool = false) {
        self.startFailure = startFailure
        self.holdsStart = holdsStart
        self.holdsStop = holdsStop
    }

    var isStartSuspended: Bool { gate.withLock { $0 != nil } }
    var isStopSuspended: Bool { stopGate.withLock { $0 != nil } }

    func finishStart() {
        gate.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    func finishStop() {
        stopGate.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        starts.withLock { $0 += 1 }
        if holdsStart { await withCheckedContinuation { continuation in gate.withLock { $0 = continuation } } }
        if let startFailure { throw startFailure }
        let (stream, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        continuation.yield(.transcript("open inbox", isFinal: true))
        events.withLock { $0 = continuation }
        return stream
    }

    func stop() async {
        let count = stops.withLock {
            $0 += 1
            return $0
        }
        if holdsStop, count == 1 {
            await withCheckedContinuation { continuation in stopGate.withLock { $0 = continuation } }
        }
        events.withLock { $0?.finish() }
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {}
}

@MainActor
struct VoiceSessionCancelRaceTests {
    private let granted = VoicePermissions(microphone: .granted, speechRecognition: .granted)

    private func session(_ capture: any SpeechCapturing) -> VoiceSession {
        VoiceSession(
            permissions: FakePermissions(granted), capture: capture,
            configuration: VoiceSessionConfiguration(language: .english, clock: FakeClock().voiceClock))
    }

    @Test func cancellingWhileStartIsInFlightStopsTheStartedCapture() async {
        let capture = GatedCapture()
        let voice = session(capture)
        voice.press()
        #expect(await waitUntil { capture.isStartSuspended })
        await voice.cancel()
        #expect(capture.stops.withLock { $0 } == 1)
        capture.finishStart()
        await voice.waitUntilSettled()
        #expect(capture.stops.withLock { $0 } == 2)
        #expect(voice.phase == .idle)
        #expect(voice.transcript.isEmpty)
    }

    @Test func releasingAfterACancelledStartRunsNothing() async {
        let capture = GatedCapture()
        let voice = session(capture)
        voice.press()
        #expect(await waitUntil { capture.isStartSuspended })
        await voice.cancel()
        voice.release()
        capture.finishStart()
        await voice.waitUntilSettled()
        #expect(voice.phase == .idle)
        #expect(voice.transcript.isEmpty)
    }

    @Test func aFailureFromACancelledStartIsNotShown() async {
        let capture = GatedCapture(startFailure: .noMicrophone)
        let voice = session(capture)
        voice.press()
        #expect(await waitUntil { capture.isStartSuspended })
        await voice.cancel()
        capture.finishStart()
        await voice.waitUntilSettled()
        #expect(voice.phase == .idle)
    }

    @Test func cancellingBeforeStartNeverStartsCapture() async {
        let capture = GatedCapture(holdsStart: false)
        let voice = session(capture)
        voice.press()
        await voice.cancel()
        await voice.waitUntilSettled()
        #expect(capture.starts.withLock { $0 } == 0)
        #expect(voice.phase == .idle)
    }

    @Test func aPressCancelledBeforeItArrivesDoesNothing() async {
        let capture = GatedCapture(holdsStart: false)
        let voice = session(capture)
        let generation = voice.generation
        await voice.cancel()
        voice.press(ifCurrent: generation)
        await voice.waitUntilSettled()
        #expect(capture.starts.withLock { $0 } == 0)
    }

    @Test func aCurrentPressStillStarts() async {
        let capture = GatedCapture()
        let voice = session(capture)
        voice.press(ifCurrent: voice.generation)
        #expect(await waitUntil { capture.isStartSuspended })
        capture.finishStart()
        await voice.waitUntilSettled()
        #expect(capture.starts.withLock { $0 } == 1)
        #expect(voice.phase == .listening)
        await voice.cancel()
    }

    @Test func cancellingWhileFinishingEmitsNoReview() async {
        let capture = GatedCapture(holdsStop: true)
        let voice = session(capture)
        voice.press()
        #expect(await waitUntil { capture.isStartSuspended })
        capture.finishStart()
        #expect(await waitUntil { voice.transcript == "open inbox" })
        voice.release()
        #expect(await waitUntil { capture.isStopSuspended })
        await voice.cancel()
        capture.finishStop()
        await voice.waitUntilSettled()
        #expect(voice.phase == .idle)
    }
}
