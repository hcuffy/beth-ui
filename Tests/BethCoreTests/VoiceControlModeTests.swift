import Foundation
import Testing

@testable import BethCore

@MainActor
final class ModeHarness {
    let control: ControlHarness
    let supervisor = FeatureSupervisor.untracked()
    let mode: VoiceControlMode
    var isPushToTalkIdle = true
    var isEnabled = true
    var utterances: [String] = []

    var session: VoiceControlSession { control.session }

    init(startError: VoiceError? = nil) {
        control = ControlHarness(startError: startError)
        mode = VoiceControlMode(
            session: control.session, environment: VoiceControlEnvironment(supervisor: supervisor, clock: control.clock.voiceClock))
        mode.isPushToTalkIdle = { [unowned self] in isPushToTalkIdle }
        mode.isEnabledBySettings = { [unowned self] in isEnabled }
        mode.onUtterance = { [unowned self] in utterances.append($0.text) }
    }

    func start() async {
        mode.start()
        await session.waitUntilSettled()
    }

    func advanceAndTick(_ duration: Duration) async {
        control.clock.advance(duration)
        mode.tick()
        await session.waitUntilSettled()
    }
}

@MainActor
struct VoiceControlModeTests {
    @Test func aNewModeIsOffAndTheMicrophoneStaysClosed() {
        let harness = ModeHarness()
        #expect(harness.session.state == .off)
        #expect(!harness.mode.isOn)
        #expect(harness.control.capture.starts.withLock { $0 } == 0)
    }

    @Test func toggleStartsAndStops() async {
        let harness = ModeHarness()
        harness.mode.toggle()
        await harness.session.waitUntilSettled()
        #expect(harness.mode.isOn)
        #expect(harness.session.state == .listening)
        harness.mode.toggle()
        await harness.session.waitUntilSettled()
        #expect(harness.session.state == .off)
        #expect(harness.control.capture.stops.withLock { $0 } == 1)
    }

    @Test func disabledVoiceInputNeverStartsAndTurnsARunningModeOff() async {
        let harness = ModeHarness()
        harness.isEnabled = false
        await harness.start()
        #expect(harness.session.state == .off)
        harness.isEnabled = true
        await harness.start()
        harness.isEnabled = false
        await harness.advanceAndTick(.zero)
        #expect(harness.session.state == .off)
    }

    @Test func fiveMinutesWithoutAMatchedCommandTurnsItOff() async {
        let harness = ModeHarness()
        await harness.start()
        await harness.advanceAndTick(.seconds(299))
        harness.mode.noteResult("Open inbox")
        harness.control.capture.send(.level(0.1))
        #expect(await waitUntil { harness.session.level == 0.1 })
        harness.control.clock.advance(.seconds(2))
        harness.mode.tick()
        #expect(harness.mode.isOn)
        harness.mode.noteResult(nil)
        await harness.advanceAndTick(.seconds(298))
        #expect(harness.session.state == .off)
    }

    @Test func speakingSuspendsUntilTheTailEnds() async {
        let harness = ModeHarness()
        await harness.start()
        harness.mode.speechBegan("alerts")
        harness.mode.speechBegan("focus")
        await harness.session.waitUntilSettled()
        #expect(harness.session.state == .suspended(.speaking))
        harness.mode.speechEnded("alerts")
        await harness.advanceAndTick(.seconds(1))
        #expect(harness.session.state == .suspended(.speaking))
        harness.mode.speechEnded("focus")
        await harness.advanceAndTick(.milliseconds(299))
        #expect(harness.session.state == .suspended(.speaking))
        await harness.advanceAndTick(.milliseconds(1))
        #expect(harness.session.state == .listening)
    }

    @Test func startingWhileBethSpeaksWaitsForTheTail() async {
        let harness = ModeHarness()
        harness.mode.speechBegan("alerts")
        await harness.start()
        #expect(harness.session.state == .suspended(.speaking))
        #expect(harness.control.capture.starts.withLock { $0 } == 0)
        harness.mode.speechEnded("alerts")
        await harness.advanceAndTick(.milliseconds(300))
        #expect(harness.session.state == .listening)
    }

    @Test func pushToTalkTakesTheMicrophoneAndGivesItBack() async {
        let harness = ModeHarness()
        await harness.start()
        harness.isPushToTalkIdle = false
        await harness.mode.yieldMicrophone()
        #expect(harness.session.state == .suspended(.pushToTalk))
        #expect(harness.control.capture.stops.withLock { $0 } == 1)
        await harness.advanceAndTick(.seconds(1))
        #expect(harness.session.state == .suspended(.pushToTalk))
        harness.isPushToTalkIdle = true
        await harness.advanceAndTick(.zero)
        #expect(harness.session.state == .listening)
    }

    @Test func startingDuringPushToTalkDoesNotOpenTheMicrophone() async {
        let harness = ModeHarness()
        harness.isPushToTalkIdle = false
        await harness.start()
        #expect(harness.session.state == .suspended(.pushToTalk))
        #expect(harness.control.capture.starts.withLock { $0 } == 0)
    }

    @Test func aDeadMicrophoneIsReportedOnceToItsOwnFeature() async {
        let harness = ModeHarness()
        await harness.start()
        harness.control.capture.send(.ended(.noMicrophone))
        #expect(await waitUntil { harness.session.state == .failed(.noMicrophone) })
        harness.mode.tick()
        harness.mode.tick()
        #expect(harness.supervisor.health(of: .voiceControl).report?.repeatCount == 1)
        #expect(harness.supervisor.health(of: .voice) == .running)
        #expect(!harness.mode.isOn)
    }

    @Test func aRefusedPermissionIsNotAFault() {
        #expect(!VoiceError.notAllowed("off").isFault)
        #expect(!VoiceError.languageUnsupported(.german).isFault)
        #expect(VoiceError.microphoneStopped.isFault)
    }

    @Test func anUtteranceIsKeptAsHeardText() async {
        let harness = ModeHarness()
        await harness.start()
        await harness.control.say("open inbox")
        #expect(harness.utterances == ["open inbox"])
        #expect(harness.mode.heard == "open inbox")
    }
}
