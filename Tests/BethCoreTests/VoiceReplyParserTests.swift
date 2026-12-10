import Foundation
import Testing

@testable import BethCore

struct VoiceReplyParserTests {
    private static let login = VoiceReplyTarget(id: "a", names: ["TST-327 Fix login", "app"])
    private static let docs = VoiceReplyTarget(id: "b", names: ["TST-400 Write docs", "site"])
    private static let targets = [login, docs]

    private func decide(_ text: String, targets: [VoiceReplyTarget] = targets) -> VoiceReplyDecision {
        VoiceReplyParser.decide(text, targets: targets)
    }

    @Test func replyWithColonSplitsAgentAndMessage() {
        #expect(decide("Reply to app: run the tests") == .reply(targetId: "a", message: "run the tests"))
    }

    @Test func tellUsesTheLongestNamePrefix() {
        #expect(decide("tell TST 327 please skip the flaky test") == .reply(targetId: "a", message: "please skip the flaky test"))
    }

    @Test func messageKeepsItsOriginalCase() {
        #expect(decide("Reply to site, Use the Swift Testing library") == .reply(targetId: "b", message: "Use the Swift Testing library"))
    }

    @Test func germanTriggerWorks() {
        #expect(decide("Antworte an app: weiter so") == .reply(targetId: "a", message: "weiter so"))
    }

    @Test func ambiguousNameListsBothAgents() {
        #expect(decide("reply to tst: go on") == .ambiguous(["TST-327 Fix login", "TST-400 Write docs"]))
    }

    @Test func unknownAgentAfterReplyToIsReported() {
        #expect(decide("reply to nobody: hello") == .unknownAgent("nobody"))
    }

    @Test func bareTellWithoutAMatchIsNotAReply() {
        #expect(decide("tell me about the build") == .notAReply)
    }

    @Test func emptyMessageIsReported() {
        #expect(decide("reply to app:") == .emptyMessage)
    }

    @Test func ordinaryCommandsAreNotReplies() {
        #expect(decide("open inbox") == .notAReply)
    }

    @Test func triggerAloneIsNotAReply() {
        #expect(decide("reply") == .notAReply)
    }

    @Test func policyRefusesSecretsAndDashes() {
        #expect(AgentReplyPolicy.refusal(for: "gh" + "p_" + String(repeating: "x", count: 36)) != nil)
        #expect(AgentReplyPolicy.refusal(for: "-rf everything") != nil)
        #expect(AgentReplyPolicy.refusal(for: "run the tests") == nil)
        #expect(AgentReplyPolicy.refusal(for: "") != nil)
    }

    @Test func commaInsideTheMessageStillFindsTheAgent() {
        #expect(decide("reply to app run the tests, then deploy") == .reply(targetId: "a", message: "run the tests, then deploy"))
    }

    @Test func bareTriggerWithSeparatorAndNoAgentIsNotAReply() {
        #expect(decide("Answer: yes") == .notAReply)
        #expect(decide("Tell me: what is on my calendar") == .notAReply)
        #expect(decide("sag, hallo") == .notAReply)
    }

    @Test func otherTriggersWork() {
        #expect(decide("sage app weiter so") == .reply(targetId: "a", message: "weiter so"))
        #expect(decide("answer site: yes") == .reply(targetId: "b", message: "yes"))
    }

    @Test func overLongMessageIsRefused() {
        let long = String(repeating: "word ", count: 500)
        #expect(decide("reply to app: \(long)") == .messageTooLong)
    }

    @Test func promptValidationRejectsControlsAndDashes() {
        #expect(!HerdrClient.isValidPrompt("line\nbreak"))
        #expect(!HerdrClient.isValidPrompt("bell\u{7f}"))
        #expect(!HerdrClient.isValidPrompt("-x"))
        #expect(!HerdrClient.isValidPrompt(String(repeating: "a", count: VoiceReplyParser.messageLimit + 1)))
        #expect(HerdrClient.isValidPrompt(String(repeating: "a", count: VoiceReplyParser.messageLimit)))
    }

    @Test func timerPolicyRequiresNoteAndRunningTimer() {
        #expect(TimerRequestPolicy.canStart(note: "work"))
        #expect(!TimerRequestPolicy.canStart(note: "  "))
        #expect(TimerRequestPolicy.canStop(isTimerRunning: true))
        #expect(!TimerRequestPolicy.canStop(isTimerRunning: false))
    }

    @Test func leadingToIsDroppedWithoutASeparator() {
        #expect(decide("tell app to skip that test") == .reply(targetId: "a", message: "skip that test"))
        #expect(decide("tell TST 327 that the build is red") == .reply(targetId: "a", message: "the build is red"))
    }

    @Test func leadingToIsKeptAfterASeparator() {
        #expect(decide("tell app: to skip that test") == .reply(targetId: "a", message: "to skip that test"))
    }

    @Test func promptRunsHerdrWithAnArgumentArray() async {
        let recorder = Recorder()
        let runner = FakeCommandRunner { request in
            recorder.add(request.arguments)
            return CommandResult(standardOutput: "")
        }
        let client = HerdrClient(executable: "/opt/homebrew/bin/herdr", runner: runner)
        #expect(await client.prompt(paneId: "p_1", text: "run tests"))
        #expect(!(await client.prompt(paneId: "-bad", text: "run tests")))
        #expect(!(await client.prompt(paneId: "p_1", text: "-x")))
        #expect(recorder.all == [["agent", "prompt", "p_1", "run tests"]])
    }
}

private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [[String]] = []

    func add(_ arguments: [String]) {
        lock.lock()
        storage.append(arguments)
        lock.unlock()
    }

    var all: [[String]] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
