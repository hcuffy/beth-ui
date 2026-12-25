import Testing

@testable import BethCore

@MainActor
struct VoiceControlBoundaryTests {
    private func audio(_ start: Int, _ end: Int) -> VoiceAudioRange {
        VoiceAudioRange(start: .seconds(start), end: .seconds(end))
    }

    private func drain(_ harness: ControlHarness) async {
        harness.capture.send(.level(0.5))
        _ = await waitUntil { harness.session.level == 0.5 }
    }

    @Test func speechFromBeforeAConfirmationOpenedCannotConfirmIt() async {
        let harness = ControlHarness()
        await harness.start()
        await harness.say("turn on focus")
        harness.capture.send(.position(.seconds(5)))
        await drain(harness)
        harness.session.finishDeciding(1, needsConfirmation: true)
        harness.capture.send(.transcript("confirm", isFinal: true, audio: audio(3, 4)))
        await drain(harness)
        #expect(harness.session.transcript == "turn on focus")
        #expect(harness.session.state == .confirming)
        harness.capture.send(.transcript("confirm", isFinal: true, audio: audio(6, 7)))
        #expect(await waitUntil { harness.session.transcript == "confirm" })
    }

    @Test func aLateFinalAfterADiscardIsRejected() async {
        let harness = ControlHarness()
        await harness.start()
        harness.capture.send(.transcript("hm", isFinal: false, audio: audio(1, 2)))
        harness.capture.send(.position(.seconds(3)))
        #expect(await waitUntil { harness.session.state == .hearing })
        await drain(harness)
        harness.clock.advance(.milliseconds(700))
        harness.session.tick()
        harness.clock.advance(.seconds(1))
        harness.session.tick()
        harness.capture.send(.transcript("confirm", isFinal: true, audio: audio(1, 2)))
        await drain(harness)
        #expect(harness.session.state == .listening)
        #expect(harness.session.transcript.isEmpty)
    }

    @Test(arguments: [false, true])
    func aSlowFinalizeNeverKeepsTheMicrophoneOpen(_ suspends: Bool) async {
        let harness = ControlHarness()
        harness.capture.blocksFinalize.withLock { $0 = true }
        await harness.start()
        harness.capture.send(.transcript("open", isFinal: false))
        #expect(await waitUntil { harness.session.state == .hearing })
        harness.clock.advance(.milliseconds(700))
        harness.session.tick()
        #expect(await waitUntil { harness.capture.finalizes.withLock { $0 } == 1 })
        if suspends { harness.session.suspend(.pushToTalk) } else { harness.session.stop() }
        #expect(await waitUntil { harness.capture.stops.withLock { $0 } == 1 })
        harness.capture.unblockFinalize()
    }

    @Test func aStaleDecisionCannotSettleANewerUtterance() async {
        let harness = ControlHarness()
        await harness.start()
        await harness.say("first")
        harness.session.stop()
        await harness.start()
        await harness.say("second")
        harness.session.finishDeciding(1, needsConfirmation: true)
        #expect(harness.session.state == .deciding)
        harness.session.finishDeciding(2, needsConfirmation: false)
        #expect(harness.session.state == .listening)
    }

    @Test func resumeRejectsALanguageChangedWhileSuspended() async {
        let harness = ControlHarness()
        await harness.start()
        harness.session.suspend(.speaking)
        let french = SpeechLanguage(localeIdentifier: "fr-FR")
        harness.session.language = french
        harness.session.resume(.speaking)
        await harness.session.waitUntilSettled()
        #expect(harness.session.state == .failed(.languageUnsupported(french)))
        #expect(harness.capture.starts.withLock { $0 } == 1)
    }
}
