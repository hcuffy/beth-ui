import Testing

@testable import BethCore

@MainActor
struct VoiceControlDrainTests {
    private func hear(_ harness: ControlHarness, level: Double) async {
        harness.capture.send(.level(level))
        #expect(await waitUntil { harness.session.level == level })
    }

    private func pass(_ harness: ControlHarness, _ milliseconds: Int) async {
        harness.clock.advance(.milliseconds(milliseconds))
        harness.session.tick()
    }

    private func expectPhraseDroppedUntilQuiet(_ harness: ControlHarness) async {
        harness.capture.send(.transcript("please do not", isFinal: true))
        await hear(harness, level: 0.8)
        await pass(harness, 500)
        harness.capture.send(.transcript("confirm", isFinal: false))
        harness.capture.send(.transcript("confirm", isFinal: true))
        await hear(harness, level: 0.9)
        await pass(harness, 699)
        #expect(harness.session.transcript.isEmpty || harness.session.transcript == "first")
        await pass(harness, 1)
        #expect(await waitUntil { harness.capture.finalizes.withLock { $0 } > 0 })
        await harness.say("confirm")
        #expect(harness.heard.last?.text == "confirm")
    }

    @Test func aPhraseSpanningAConfirmationIsIgnoredUntilQuiet() async {
        let harness = ControlHarness()
        await harness.start()
        await harness.say("first")
        await hear(harness, level: 0.7)
        harness.session.finishDeciding(1, needsConfirmation: true)
        await expectPhraseDroppedUntilQuiet(harness)
        #expect(harness.heard.map(\.text) == ["first", "confirm"])
    }

    @Test func theTailOfACappedSentenceIsIgnoredUntilQuiet() async {
        let harness = ControlHarness()
        await harness.start()
        harness.capture.send(.transcript("a long sentence", isFinal: false))
        #expect(await waitUntil { harness.session.state == .hearing })
        for step in 0..<30 {
            await hear(harness, level: step.isMultiple(of: 2) ? 0.8 : 0.9)
            await pass(harness, 500)
        }
        #expect(harness.session.state == .listening)
        await expectPhraseDroppedUntilQuiet(harness)
        #expect(harness.heard.map(\.text) == ["confirm"])
    }

    @Test func resumingIntoAConfirmationIgnoresSpeechUntilQuiet() async {
        let harness = ControlHarness()
        await harness.start()
        await harness.say("first")
        harness.session.finishDeciding(1, needsConfirmation: true)
        harness.session.suspend(.speaking)
        harness.session.resume(.speaking)
        await harness.session.waitUntilSettled()
        harness.capture.send(.transcript("confirm", isFinal: true))
        await hear(harness, level: 0.1)
        #expect(harness.session.transcript.isEmpty)
        await pass(harness, 700)
        await harness.say("confirm")
        #expect(harness.heard.map(\.text) == ["first", "confirm"])
    }
}
