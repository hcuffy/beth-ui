import Foundation
import Testing

@testable import BethCore

struct VoiceReachRouteTests {
    private func route(_ text: String, _ surroundings: VoiceControlSurroundings) -> VoiceControlRoute {
        VoiceControlRoute.resolve(text, language: .english, surroundings: surroundings)
    }

    @Test func scrollingWorksWithASheetOpen() {
        let modal = VoiceControlSurroundings(isAppActive: true, isModalOpen: true)
        #expect(route("scroll down", modal) == .direct(.scroll(.down)))
        #expect(route("type hello", modal) == .ignore(.modalOpen))
        #expect(route("what can i say", modal) == .ignore(.modalOpen))
        #expect(route("item three", modal) == .ignore(.modalOpen))
    }

    @Test func scrollingAndTypingRunWithoutOpeningAWindow() {
        let front = VoiceControlSurroundings(isAppActive: true)
        #expect(route("scroll up", front) == .direct(.scroll(.up)))
        #expect(route("type hello", front) == .direct(.typeText("hello")))
        #expect(route("what can i say", front) == .command("what can i say"))
    }

    @Test func nothingIsTypedOrScrolledBehindOtherApps() {
        let behind = VoiceControlSurroundings(isAppActive: false)
        #expect(route("type hello", behind) == .ignore(.notFrontmost))
        #expect(route("scroll down", behind) == .ignore(.notFrontmost))
    }
}

struct VoiceTypingPolicyTests {
    private func refusal(_ focus: VoiceTypingFocus, isAppActive: Bool = true, isBlocked: Bool = false) -> String? {
        VoiceTypingPolicy.refusal(for: VoiceTypingSurface(focus: focus, isAppActive: isAppActive, isBlocked: isBlocked))
    }

    @Test(arguments: [(true, false), (false, false), (true, true), (false, true)])
    func theTerminalIsAlwaysBlocked(_ isAppActive: Bool, _ isBlocked: Bool) {
        #expect(refusal(.terminal, isAppActive: isAppActive, isBlocked: isBlocked) == "Voice typing is blocked in the terminal.")
    }

    @Test func onlyAPlainTextFieldInFrontTakesText() {
        #expect(refusal(.textField) == nil)
        #expect(refusal(.textField, isAppActive: false) != nil)
        #expect(refusal(.textField, isBlocked: true) != nil)
        #expect(refusal(.secureField) != nil)
        #expect(refusal(.nothing) != nil)
    }
}

struct VoiceScrollTests {
    private let metrics = VoiceScrollMetrics(offset: 300, visible: 100, content: 1000)

    @Test(arguments: [(VoiceScroll.up, 220.0), (.down, 380), (.top, 0), (.bottom, 900)])
    func targets(_ scroll: VoiceScroll, _ expected: Double) {
        #expect(metrics.target(for: scroll) == expected)
    }

    @Test func targetsStayInsideTheContentAndItsInsets() {
        var inset = VoiceScrollMetrics(offset: 0, visible: 100, content: 150)
        inset.leadingInset = 20
        #expect(inset.target(for: .up) == -20)
        #expect(inset.target(for: .down) == 50)
    }

    @Test func shortContentCannotScroll() {
        #expect(!VoiceScrollMetrics(offset: 0, visible: 100, content: 80).canScroll)
        #expect(metrics.canScroll)
    }

    @Test func picksTheFocusedThenTheLargestOrTheTopmost() {
        let small = VoiceScrollCandidate(area: 10, hasFocus: true)
        let large = VoiceScrollCandidate(area: 90, hasFocus: false)
        let last = VoiceScrollCandidate(area: 5, hasFocus: false)
        #expect(VoiceScrollCandidate.pick([], prefersTopmost: false) == nil)
        #expect(VoiceScrollCandidate.pick([large, small], prefersTopmost: false) == 1)
        #expect(VoiceScrollCandidate.pick([last, large], prefersTopmost: false) == 1)
        #expect(VoiceScrollCandidate.pick([large, last], prefersTopmost: true) == 1)
        var still = last
        still.canScroll = false
        #expect(VoiceScrollCandidate.pick([large, still], prefersTopmost: true) == nil)
        #expect(VoiceScrollCandidate.pick([still, large], prefersTopmost: false) == 1)
    }
}

struct VoiceReachSupportTests {
    @Test func rowNumbersStartAtOne() {
        #expect(VoiceRows.numbers(for: ["a", "b"]) == ["a": 1, "b": 2])
        #expect(VoiceRows.id(at: 2, in: ["a", "b"]) == "b")
        #expect(VoiceRows.id(at: 0, in: ["a"]) == nil)
        #expect(VoiceRows.id(at: 3, in: ["a"]) == nil)
    }

    @Test func aRunningTaskStartSaysToWait() {
        #expect(VoiceCancelNotice.message(isStartTaskRunning: true, isModalOpen: true) == "Wait for it to finish.")
        #expect(VoiceCancelNotice.message(isStartTaskRunning: false, isModalOpen: true) == "Close this one by hand.")
        #expect(VoiceCancelNotice.message(isStartTaskRunning: false, isModalOpen: false) == "Nothing to cancel.")
    }

    private func card(utterance: Int, createdAt: Date = Date(timeIntervalSince1970: 0)) -> VoiceConfirmation {
        VoiceConfirmation(subject: .action(.stopTimer), effect: "Stop the timer.", utterance: utterance, createdAt: createdAt)
    }

    @Test func eachUtteranceSpeaksOneResult() {
        var feedback = VoiceSpokenFeedback()
        #expect(feedback.finished("Open inbox") == "Open inbox")
        #expect(feedback.finished("Open inbox") == nil)
        feedback.begin()
        #expect(feedback.notice("Nothing to undo.") == "Nothing to undo.")
        #expect(feedback.finished("Undo") == nil)
        feedback.begin()
        #expect(feedback.confirmation(card(utterance: 1)) == "Stop the timer. Say confirm or cancel.")
        #expect(feedback.finished("Stop timer") == nil)
    }

    @Test func unmatchedSpeechStaysSilent() {
        var feedback = VoiceSpokenFeedback()
        #expect(feedback.finished(nil) == nil)
    }

    @Test func aConfirmationIsAskedOnce() {
        var feedback = VoiceSpokenFeedback()
        var keyed = card(utterance: 1)
        #expect(feedback.confirmation(keyed) != nil)
        keyed.keyedAt = Date(timeIntervalSince1970: 5)
        feedback.begin()
        #expect(feedback.confirmation(keyed) == nil)
        #expect(feedback.confirmation(card(utterance: 2)) != nil)
        #expect(feedback.confirmation(card(utterance: 2, createdAt: Date(timeIntervalSince1970: 9))) != nil)
    }

    @MainActor
    @Test func spokenFeedbackIsOffUntilTurnedOn() throws {
        let defaults = try #require(UserDefaults(suiteName: "voice-feedback-\(UUID().uuidString)"))
        let preferences = VoiceControlPreferences(userDefaults: defaults)
        #expect(!preferences.speaksFeedback)
        preferences.speaksFeedback = true
        #expect(VoiceControlPreferences(userDefaults: defaults).speaksFeedback)
    }

    @Test func aRepeatedCallbackNeverReopensTheGateEarly() {
        let now = SuspendingClock().now
        var gate = SpeechGate()
        let first = gate.began()
        let second = gate.began()
        gate.ended(first, at: now)
        gate.ended(first, at: now)
        let isOpenedEarly = gate.open(at: now.advanced(by: .seconds(1)))
        #expect(!isOpenedEarly)
        #expect(gate.isClosed)
        gate.ended(second, at: now)
        let isOpened = gate.open(at: now.advanced(by: SpeechGate.tail))
        #expect(isOpened)
    }

    @Test func aLateCallbackForAnEarlierUtteranceLeavesTheNextOneAlone() {
        let now = SuspendingClock().now
        var gate = SpeechGate()
        let first = gate.began()
        gate.ended(first, at: now)
        let second = gate.began()
        gate.ended(first, at: now)
        let isOpenedEarly = gate.open(at: now.advanced(by: .seconds(1)))
        #expect(first != second)
        #expect(!isOpenedEarly)
    }
}
