import Testing

@testable import BethCore

@MainActor
struct VoiceSessionMicrophoneTests {
    private let clock = FakeClock()
    private let granted = VoicePermissions(microphone: .granted, speechRecognition: .granted)

    private func session(_ capture: FakeCapture) -> VoiceSession {
        VoiceSession(
            permissions: FakePermissions(granted), capture: capture,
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

    @Test func aStreamThatEndsEarlyIsReportedNotListening() async {
        let capture = FakeCapture()
        let voice = session(capture)
        await hold(voice)
        await capture.stop()
        #expect(await waitUntil { voice.phase == .failed(VoiceError.microphoneStopped.message) })
        await letGo(voice)
        #expect(voice.phase == .failed(VoiceError.microphoneStopped.message))
    }

    @Test func anEndEventCarriesItsError() async {
        let capture = FakeCapture()
        let voice = session(capture)
        await hold(voice)
        capture.send(.ended(.noMicrophone))
        await capture.stop()
        #expect(await waitUntil { voice.phase == .failed(VoiceError.noMicrophone.message) })
    }

    @Test func aDeadMicrophoneIsReportedAfterThreeSeconds() async {
        let capture = FakeCapture()
        let voice = session(capture)
        await hold(voice)
        clock.advance(.seconds(3))
        await voice.checkMicrophone()
        #expect(voice.phase == .failed(VoiceError.microphoneStopped.message))
        #expect(capture.stops.withLock { $0 } == 1)
    }

    @Test func anEndWhileFinishingDropsTheHalfHeardWords() async {
        let capture = FakeCapture()
        capture.endsOnStop.withLock { $0 = .noMicrophone }
        let voice = session(capture)
        await hold(voice)
        capture.send(.transcript("delete the", isFinal: false))
        #expect(await waitUntil { voice.transcript == "delete the" })
        await letGo(voice)
        #expect(voice.phase == .failed(VoiceError.noMicrophone.message))
        #expect(voice.transcript.isEmpty)
    }

    @Test func anEndWhileFinishingSilenceStaysQuiet() async {
        let capture = FakeCapture()
        capture.endsOnStop.withLock { $0 = .noMicrophone }
        let voice = session(capture)
        await hold(voice)
        await letGo(voice)
        #expect(voice.phase == .notice("I did not hear anything."))
    }
}
