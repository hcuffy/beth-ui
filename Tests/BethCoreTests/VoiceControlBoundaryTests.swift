import Testing

@testable import BethCore

@MainActor
struct VoiceControlBoundaryTests {
    private func audio(_ start: Int, _ end: Int) -> VoiceAudioRange {
        VoiceAudioRange(start: .seconds(start), end: .seconds(end))
    }

    private func drain(_ harness: ControlHarness) async {
        harness.capture.send(.level(0.15))
        _ = await waitUntil { harness.session.level == 0.15 }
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

    @Test func aPartialReachingBackBeforeTheBoundaryStillEndsTheNextTurn() async {
        let harness = ControlHarness()
        await harness.start()
        harness.capture.send(.position(.seconds(5)))
        await drain(harness)
        await harness.say("first")
        harness.session.finishDeciding(1, needsConfirmation: true)
        harness.capture.send(.transcript("old", isFinal: false, audio: audio(3, 5)))
        harness.capture.send(.transcript("old", isFinal: true, audio: audio(3, 5)))
        harness.capture.send(.level(0.1))
        #expect(await waitUntil { harness.session.level == 0.1 })
        #expect(harness.session.transcript == "first")
        harness.capture.send(.transcript("confirm", isFinal: false, audio: audio(3, 8)))
        #expect(await waitUntil { harness.session.transcript == "confirm" })
        harness.clock.advance(.milliseconds(700))
        harness.session.tick()
        harness.capture.send(.transcript("confirm", isFinal: true, audio: audio(6, 7)))
        harness.capture.send(.level(0.2))
        #expect(await waitUntil { harness.session.level == 0.2 })
        harness.clock.advance(.milliseconds(700))
        harness.session.tick()
        #expect(harness.heard.map(\.text) == ["first", "confirm"])
    }

    @Test func aPartialMovesToHearingAfterAnEarlierTurn() async {
        let harness = ControlHarness()
        await harness.start()
        harness.capture.send(.position(.seconds(5)))
        await drain(harness)
        await harness.say("first")
        harness.session.finishDeciding(1, needsConfirmation: false)
        harness.capture.send(.transcript("open", isFinal: false, audio: audio(3, 8)))
        #expect(await waitUntil { harness.session.state == .hearing })
    }

    @Test func loudAudioNeverFinalizesOrDeliversUntilItIsQuiet() async {
        let harness = ControlHarness()
        await harness.start()
        harness.capture.send(.transcript("mark it done", isFinal: true))
        #expect(await waitUntil { harness.session.state == .hearing })
        for step in 0..<6 {
            let level = step.isMultiple(of: 2) ? 0.8 : 0.9
            harness.capture.send(.level(level))
            #expect(await waitUntil { harness.session.level == level })
            harness.clock.advance(.milliseconds(500))
            harness.session.tick()
        }
        #expect(harness.heard.isEmpty)
        #expect(harness.capture.finalizes.withLock { $0 } == 0)
        harness.clock.advance(.milliseconds(700))
        harness.session.tick()
        #expect(await waitUntil { harness.capture.finalizes.withLock { $0 } == 1 })
        #expect(harness.heard.isEmpty)
    }
}
