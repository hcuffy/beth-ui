import Foundation
import Synchronization
import Testing

@testable import BethCore

final class FakePermissions: VoicePermissionProviding {
    let state: Mutex<VoicePermissions>
    let afterRequest: VoicePermissions
    let requests = Mutex(0)

    init(_ initial: VoicePermissions, afterRequest: VoicePermissions? = nil) {
        state = Mutex(initial)
        self.afterRequest = afterRequest ?? initial
    }

    func current() async -> VoicePermissions { state.withLock { $0 } }

    func request() async -> VoicePermissions {
        requests.withLock { $0 += 1 }
        state.withLock { $0 = afterRequest }
        return afterRequest
    }
}

final class FakeCapture: SpeechCapturing {
    let continuation = Mutex<AsyncStream<VoiceCaptureEvent>.Continuation?>(nil)
    let startError: VoiceError?
    let starts = Mutex(0)
    let stops = Mutex(0)
    let installs = Mutex<[SpeechLanguage]>([])
    let endsOnStop = Mutex<VoiceError?>(nil)

    init(startError: VoiceError? = nil) {
        self.startError = startError
    }

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        starts.withLock { $0 += 1 }
        if let startError { throw startError }
        let (stream, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        self.continuation.withLock { $0 = continuation }
        return stream
    }

    func stop() async {
        stops.withLock { $0 += 1 }
        if let error = endsOnStop.withLock({ $0 }) { send(.ended(error)) }
        continuation.withLock { $0?.finish() }
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {
        installs.withLock { $0.append(language) }
    }

    func send(_ event: VoiceCaptureEvent) {
        continuation.withLock { _ = $0?.yield(event) }
    }
}

@MainActor
struct VoiceSessionTests {
    private let clock = FakeClock()
    private let granted = VoicePermissions(microphone: .granted, speechRecognition: .granted)

    private func session(_ permissions: FakePermissions, _ capture: FakeCapture) -> VoiceSession {
        VoiceSession(
            permissions: permissions, capture: capture,
            configuration: VoiceSessionConfiguration(language: .english, clock: clock.voiceClock))
    }

    private func hold(_ voice: VoiceSession) async {
        voice.press()
        await voice.waitUntilSettled()
    }

    private func letGo(_ voice: VoiceSession) async {
        voice.release()
        await voice.waitUntilSettled()
    }

    @Test func announceShowsANoticeOnlyWhenIdle() async {
        let voice = session(FakePermissions(granted), FakeCapture())
        voice.announce("Go to Inbox")
        #expect(voice.phase == .notice("Go to Inbox"))
        voice.dismiss()
        await hold(voice)
        #expect(voice.phase == .listening)
        voice.announce("Go to Agents")
        #expect(voice.phase == .listening)
    }

    @Test func speechBecomesAReviewableTranscriptAndNothingElse() async {
        let capture = FakeCapture()
        let voice = session(FakePermissions(granted), capture)
        await hold(voice)
        #expect(voice.phase == .listening)
        capture.send(.level(0.4))
        capture.send(.transcript("open the", isFinal: false))
        #expect(await waitUntil { voice.transcript == "open the" && voice.level == 0.4 })
        capture.send(.transcript("open the inbox", isFinal: true))
        capture.send(.transcript("please", isFinal: false))
        #expect(await waitUntil { voice.transcript == "open the inbox please" })
        await letGo(voice)
        #expect(voice.phase == .review("open the inbox please"))
        #expect(voice.level == 0)
        #expect(capture.stops.withLock { $0 } == 1)
    }

    @Test func silenceIsReportedNotTreatedAsACommand() async {
        let capture = FakeCapture()
        let voice = session(FakePermissions(granted), capture)
        await hold(voice)
        await letGo(voice)
        #expect(voice.phase == .notice("I did not hear anything."))
    }

    @Test func firstUseAsksForPermissionAndDoesNotListenIfTheKeyWasReleased() async {
        let fresh = VoicePermissions(microphone: .notDetermined, speechRecognition: .notDetermined)
        let permissions = FakePermissions(fresh, afterRequest: granted)
        let capture = FakeCapture()
        let voice = session(permissions, capture)
        voice.press()
        voice.release()
        await voice.waitUntilSettled()
        #expect(permissions.requests.withLock { $0 } == 1)
        #expect(capture.starts.withLock { $0 } == 0)
        #expect(voice.phase == .notice("Voice is ready. Hold the key and speak."))
    }

    @Test func grantedPermissionIsNotAskedAgain() async {
        let permissions = FakePermissions(granted)
        let voice = session(permissions, FakeCapture())
        await hold(voice)
        #expect(permissions.requests.withLock { $0 } == 0)
    }

    @Test func deniedMicrophoneBlocksWithAnExplanationAndOpensSettings() async {
        let denied = VoicePermissions(microphone: .denied, speechRecognition: .granted)
        let capture = FakeCapture()
        let voice = session(FakePermissions(denied), capture)
        await hold(voice)
        guard case .blocked(let block) = voice.phase else {
            Issue.record("expected blocked, got \(voice.phase)")
            return
        }
        #expect(block.kind == .microphone)
        #expect(block.canOpenSettings)
        #expect(block.message.contains("Privacy & Security → Microphone"))
        #expect(capture.starts.withLock { $0 } == 0)
    }

    @Test func deniedAfterThePromptBlocks() async {
        let fresh = VoicePermissions(microphone: .notDetermined, speechRecognition: .notDetermined)
        let after = VoicePermissions(microphone: .granted, speechRecognition: .denied)
        let voice = session(FakePermissions(fresh, afterRequest: after), FakeCapture())
        await hold(voice)
        #expect(voice.phase == .blocked(VoiceBlock(kind: .speechRecognition, status: .denied)))
    }

    @Test func restrictedAccessCannotOpenSettings() async {
        let restricted = VoicePermissions(microphone: .restricted, speechRecognition: .granted)
        let voice = session(FakePermissions(restricted), FakeCapture())
        await hold(voice)
        guard case .blocked(let block) = voice.phase else {
            Issue.record("expected blocked")
            return
        }
        #expect(!block.canOpenSettings)
        #expect(block.message.contains("restricted"))
    }

    @Test func aMissingModelOffersAnInstallThenAsksToTryAgain() async {
        let capture = FakeCapture(startError: .modelNotInstalled(.german))
        let voice = VoiceSession(
            permissions: FakePermissions(granted), capture: capture,
            configuration: VoiceSessionConfiguration(language: .german, clock: clock.voiceClock))
        await hold(voice)
        #expect(voice.phase == .needsModel(.german))
        await voice.installModel()
        #expect(capture.installs.withLock { $0 } == [.german])
        #expect(voice.phase == .notice("The \(SpeechLanguage.german.title) speech model is installed. Hold the key and speak."))
    }

    @Test func engineErrorsBecomeReadableFailures() async {
        let voice = session(FakePermissions(granted), FakeCapture(startError: .onDeviceUnavailable(.english)))
        await hold(voice)
        guard case .failed(let message) = voice.phase else {
            Issue.record("expected failed")
            return
        }
        #expect(message.contains("never sends your voice to a server"))
    }

    @Test func cancelStopsCaptureAndDropsTheTranscript() async {
        let capture = FakeCapture()
        let voice = session(FakePermissions(granted), capture)
        await hold(voice)
        capture.send(.transcript("secret", isFinal: false))
        #expect(await waitUntil { voice.transcript == "secret" })
        await voice.cancel()
        #expect(voice.phase == .idle)
        #expect(voice.transcript.isEmpty)
        #expect(capture.stops.withLock { $0 } == 1)
    }

    @Test func aSecondBeginWhileListeningIsIgnored() async {
        let capture = FakeCapture()
        let voice = session(FakePermissions(granted), capture)
        await hold(voice)
        voice.press()
        await voice.waitUntilSettled()
        #expect(capture.starts.withLock { $0 } == 1)
    }

    @Test func dismissLeavesReviewAndNeverWhileBusy() async {
        let capture = FakeCapture()
        let voice = session(FakePermissions(granted), capture)
        await hold(voice)
        voice.dismiss()
        #expect(voice.phase == .listening)
        capture.send(.transcript("hello", isFinal: true))
        #expect(await waitUntil { voice.transcript == "hello" })
        await letGo(voice)
        voice.dismiss()
        #expect(voice.phase == .idle)
    }
}
