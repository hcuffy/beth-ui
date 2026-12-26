import Testing

@testable import BethCore

struct UtteranceEndpointerTests {
    private let start = SuspendingClock().now

    private func at(_ milliseconds: Int) -> SuspendingClock.Instant {
        start.advanced(by: .milliseconds(milliseconds))
    }

    @Test func silenceNeverEndsATurn() {
        var endpointer = UtteranceEndpointer()
        #expect(endpointer.poll(at: at(60_000)) == nil)
        endpointer.receive("  ", isFinal: true, at: at(0))
        #expect(!endpointer.isHearing)
        #expect(endpointer.poll(at: at(60_000)) == nil)
    }

    @Test func finalTextEndsTheTurnAfterTheSilence() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("open inbox", isFinal: true, at: at(0))
        #expect(endpointer.poll(at: at(699)) == nil)
        #expect(endpointer.poll(at: at(700)) == .turn("open inbox"))
        #expect(!endpointer.isHearing)
        #expect(endpointer.poll(at: at(2000)) == nil)
    }

    @Test func partialTextIsFinalizedNeverActedOn() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("open in", isFinal: false, at: at(0))
        #expect(endpointer.poll(at: at(700)) == .finalize)
        #expect(endpointer.poll(at: at(800)) == nil)
        endpointer.receive("open inbox", isFinal: true, at: at(900))
        #expect(endpointer.poll(at: at(1600)) == .turn("open inbox"))
    }

    @Test func wordsArrivingLongAfterAFlushStillMakeATurn() {
        var endpointer = UtteranceEndpointer()
        endpointer.hear(level: 1, at: at(0))
        #expect(endpointer.poll(at: at(700)) == .finalize)
        #expect(endpointer.poll(at: at(5000)) == nil)
        endpointer.receive("open inbox", isFinal: true, at: at(5100))
        #expect(endpointer.poll(at: at(5799)) == nil)
        #expect(endpointer.poll(at: at(5800)) == .turn("open inbox"))
    }

    @Test func soundAfterAnUnansweredFlushAsksForAnotherOne() {
        var endpointer = UtteranceEndpointer()
        endpointer.hear(level: 1, at: at(0))
        #expect(endpointer.poll(at: at(700)) == .finalize)
        endpointer.hear(level: 1, at: at(3000))
        #expect(endpointer.poll(at: at(3699)) == nil)
        #expect(endpointer.poll(at: at(3700)) == .finalize)
    }

    @Test func unchangedNoisePartialsAreDiscarded() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("hm", isFinal: false, at: at(0))
        endpointer.receive("hm", isFinal: false, at: at(600))
        #expect(endpointer.poll(at: at(700)) == .finalize)
        #expect(endpointer.poll(at: at(1700)) == .discard)
        #expect(endpointer.text.isEmpty)
    }

    @Test func speechStillRunningAtTheCapIsDiscardedWhole() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("one", isFinal: true, at: at(0))
        for step in 1...29 {
            endpointer.receive("word \(step)", isFinal: false, at: at(step * 500))
            #expect(endpointer.poll(at: at(step * 500)) == nil)
        }
        #expect(endpointer.poll(at: at(15_000)) == .discard)
        #expect(endpointer.text.isEmpty)
    }

    @Test func finalTextStillGrowingAtTheCapIsDiscarded() {
        var endpointer = UtteranceEndpointer()
        for step in 0...30 {
            endpointer.receive("word", isFinal: true, at: at(step * 500))
        }
        #expect(endpointer.poll(at: at(15_000)) == .discard)
    }

    @Test func finalTextWithAPendingPartialIsDiscardedWhole() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("mark it done", isFinal: true, at: at(0))
        endpointer.receive("no wait do not", isFinal: false, at: at(200))
        #expect(endpointer.poll(at: at(900)) == .finalize)
        #expect(endpointer.poll(at: at(1900)) == .discard)
    }

    @Test func loudAudioHoldsTheTurnOpenDespiteUnchangedText() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("mark it done", isFinal: false, at: at(0))
        for step in 1...30 {
            endpointer.hear(level: 0.8, at: at(step * 100))
            #expect(endpointer.poll(at: at(step * 100)) == nil)
        }
        endpointer.hear(level: 0.1, at: at(3100))
        #expect(endpointer.poll(at: at(3699)) == nil)
        #expect(endpointer.poll(at: at(3700)) == .finalize)
    }

    @Test func speechHeardAfterTheLastFinalIsFlushedBeforeTheTurn() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("mark it done", isFinal: true, at: at(0))
        endpointer.hear(level: 0.8, at: at(500))
        #expect(endpointer.poll(at: at(1200)) == .finalize)
        endpointer.receive("no wait", isFinal: true, at: at(1300))
        #expect(endpointer.poll(at: at(2000)) == .turn("mark it done no wait"))
    }

    @Test func aFlushThatBringsNothingStillEndsTheTurn() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("open inbox", isFinal: true, at: at(0))
        endpointer.hear(level: 0.8, at: at(100))
        #expect(endpointer.poll(at: at(800)) == .finalize)
        #expect(endpointer.poll(at: at(1800)) == .turn("open inbox"))
    }

    @Test func aSoundWithoutTextIsFinalizedOnceAfterTheSilence() {
        var endpointer = UtteranceEndpointer()
        endpointer.hear(level: 0.8, at: at(0))
        #expect(endpointer.poll(at: at(699)) == nil)
        #expect(endpointer.poll(at: at(700)) == .finalize)
        #expect(endpointer.poll(at: at(3000)) == nil)
    }
}
