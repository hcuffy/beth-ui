import Testing

@testable import BethCore

@MainActor
final class ControlHarness {
    let clock = FakeClock()
    let capture: FakeContinuousCapture
    let session: VoiceControlSession
    var heard: [VoiceUtterance] = []

    init(language: SpeechLanguage = .english, startError: VoiceError? = nil, permissions: GrantedVoicePermissions = .init()) {
        capture = FakeContinuousCapture(startError: startError)
        session = VoiceControlSession(
            permissions: permissions, capture: capture,
            configuration: VoiceSessionConfiguration(language: language, clock: clock.voiceClock))
        session.onUtterance = { [weak self] in self?.heard.append($0) }
    }

    func start() async {
        session.start()
        await session.waitUntilSettled()
    }

    func say(_ text: String) async {
        capture.send(.transcript(text, isFinal: true))
        _ = await waitUntil { self.session.transcript == text }
        clock.advance(.milliseconds(700))
        session.tick()
    }
}

@MainActor
struct VoiceControlSessionTests {
    @Test func aTurnGoesThroughHearingDecidingAndConfirming() async {
        let harness = ControlHarness()
        let session = harness.session
        session.contextualStrings = ["Inbox"]
        await harness.start()
        #expect(session.state == .listening)
        #expect(harness.capture.strings.withLock { $0 } == ["Inbox"])
        harness.capture.send(.transcript("turn on", isFinal: false))
        #expect(await waitUntil { session.state == .hearing })
        await harness.say("turn on focus")
        #expect(session.state == .deciding)
        session.finishDeciding(1, needsConfirmation: true)
        #expect(session.state == .confirming)
        await harness.say("confirm")
        #expect(harness.heard.map(\.text) == ["turn on focus", "confirm"])
        #expect(harness.heard.map(\.number) == [1, 2])
        session.finishDeciding(2, needsConfirmation: false)
        #expect(session.state == .listening)
    }

    @Test func cancellingAConfirmationReturnsToListening() async {
        let harness = ControlHarness()
        await harness.start()
        await harness.say("turn on focus")
        harness.session.finishDeciding(1, needsConfirmation: true)
        harness.session.finishConfirming()
        #expect(harness.session.state == .listening)
    }

    @Test func aPartialNeverBecomesAnUtterance() async {
        let harness = ControlHarness()
        await harness.start()
        harness.capture.send(.transcript("hm", isFinal: false))
        #expect(await waitUntil { harness.session.state == .hearing })
        harness.clock.advance(.milliseconds(700))
        harness.session.tick()
        #expect(await waitUntil { harness.capture.finalizes.withLock { $0 } == 1 })
        harness.clock.advance(.seconds(1))
        harness.session.tick()
        #expect(harness.session.state == .listening)
        #expect(harness.heard.isEmpty)
    }

    @Test(arguments: [VoiceSuspension.pushToTalk, .speaking])
    func suspendReleasesTheMicrophoneAndResumeListensAgain(_ suspension: VoiceSuspension) async {
        let harness = ControlHarness()
        await harness.start()
        harness.session.suspend(suspension)
        await harness.session.waitUntilSettled()
        #expect(harness.session.state == .suspended(suspension))
        #expect(harness.capture.stops.withLock { $0 } == 1)
        harness.clock.advance(.seconds(10))
        harness.session.tick()
        #expect(harness.session.state == .suspended(suspension))
        harness.session.resume(suspension)
        await harness.session.waitUntilSettled()
        #expect(harness.session.state == .listening)
        #expect(harness.capture.starts.withLock { $0 } == 2)
    }

    @Test func overlappingSuspensionsResumeOnlyWhenAllEndAndKeepTheConfirmation() async {
        let harness = ControlHarness()
        await harness.start()
        await harness.say("turn on focus")
        harness.session.finishDeciding(1, needsConfirmation: true)
        harness.session.suspend(.speaking)
        harness.session.suspend(.pushToTalk)
        harness.session.resume(.pushToTalk)
        #expect(harness.session.state == .suspended(.speaking))
        harness.session.resume(.speaking)
        await harness.session.waitUntilSettled()
        #expect(harness.session.state == .confirming)
    }

    @Test func anEndedStreamIsAFailureNotListening() async {
        let harness = ControlHarness()
        await harness.start()
        harness.capture.end()
        #expect(await waitUntil { harness.session.state == .failed(.microphoneStopped) })
        harness.session.stop()
        #expect(harness.session.state == .off)
    }

    @Test func noAudioLevelForThreeSecondsMeansADeadMicrophone() async {
        let harness = ControlHarness()
        await harness.start()
        harness.clock.advance(.seconds(2))
        harness.capture.send(.level(0.2))
        #expect(await waitUntil { harness.session.level == 0.2 })
        harness.clock.advance(.seconds(2))
        harness.session.tick()
        #expect(harness.session.state == .listening)
        harness.clock.advance(.seconds(1))
        harness.session.tick()
        #expect(harness.session.state == .failed(.microphoneStopped))
    }

    @Test func aFailureEventFromTheCaptureIsReported() async {
        let harness = ControlHarness()
        await harness.start()
        harness.capture.send(.ended(.noMicrophone))
        #expect(await waitUntil { harness.session.state == .failed(.noMicrophone) })
        await harness.session.waitUntilSettled()
        #expect(harness.capture.stops.withLock { $0 } == 1)
    }

    @Test func unsupportedLanguagesFailWithoutOpeningTheMicrophone() async {
        let french = SpeechLanguage(localeIdentifier: "fr-FR")
        let harness = ControlHarness(language: french)
        await harness.start()
        #expect(harness.session.state == .failed(.languageUnsupported(french)))
        #expect(harness.capture.starts.withLock { $0 } == 0)
    }

    @Test func germanIsSupportedAndStartErrorsAreReported() async {
        let harness = ControlHarness(language: .german, startError: .modelNotInstalled(.german))
        await harness.start()
        #expect(harness.session.state == .failed(.modelNotInstalled(.german)))
    }

    @Test func deniedAccessFails() async {
        let denied = GrantedVoicePermissions(value: VoicePermissions(microphone: .denied, speechRecognition: .granted))
        let harness = ControlHarness(permissions: denied)
        await harness.start()
        guard case .failed = harness.session.state else {
            Issue.record("expected failed")
            return
        }
        #expect(harness.capture.starts.withLock { $0 } == 0)
    }

    @Test func stoppingWhileStartingLeavesTheMicrophoneClosed() async {
        let harness = ControlHarness()
        harness.session.start()
        harness.session.stop()
        await harness.session.waitUntilSettled()
        #expect(harness.session.state == .off)
        #expect(harness.capture.starts.withLock { $0 } == 0)
    }
}
