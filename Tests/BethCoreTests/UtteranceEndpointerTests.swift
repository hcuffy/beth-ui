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

    @Test func unchangedNoisePartialsAreDiscarded() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("hm", isFinal: false, at: at(0))
        endpointer.receive("hm", isFinal: false, at: at(600))
        #expect(endpointer.poll(at: at(700)) == .finalize)
        #expect(endpointer.poll(at: at(1700)) == .discard)
        #expect(endpointer.text.isEmpty)
    }

    @Test func longSpeechIsCutAtTheCap() {
        var endpointer = UtteranceEndpointer()
        endpointer.receive("one", isFinal: true, at: at(0))
        for step in 1...29 {
            endpointer.receive("word \(step)", isFinal: false, at: at(step * 500))
            #expect(endpointer.poll(at: at(step * 500)) == nil)
        }
        #expect(endpointer.poll(at: at(15_000)) == .finalize)
        endpointer.receive("still talking", isFinal: false, at: at(15_500))
        #expect(endpointer.poll(at: at(16_000)) == .turn("one"))
        #expect(endpointer.text.isEmpty)
    }
}
