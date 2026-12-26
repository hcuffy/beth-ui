import Foundation
import Testing

@testable import BethCore

struct VoiceControlRouteTests {
    private func route(_ text: String, _ surroundings: VoiceControlSurroundings, language: SpeechLanguage = .english) -> VoiceControlRoute {
        VoiceControlRoute.resolve(text, language: language, surroundings: surroundings)
    }

    @Test(arguments: ["stop listening", "Exit voice control."])
    func stopWorksEverywhere(_ text: String) {
        #expect(route(text, VoiceControlSurroundings(isAppActive: false, isModalOpen: true)) == .stop)
    }

    @Test func behindOtherAppsOnlyShowBethAndStopWork() {
        let behind = VoiceControlSurroundings(isAppActive: false)
        #expect(route("show Beth", behind) == .showBeth)
        #expect(route("open inbox", behind) == .ignore(.notFrontmost))
        #expect(route("confirm", behind) == .ignore(.notFrontmost))
        #expect(route("zeig Beth", behind, language: .german) == .showBeth)
    }

    @Test func withADialogOpenOnlyCancelWorks() {
        let modal = VoiceControlSurroundings(isAppActive: true, isModalOpen: true)
        #expect(route("cancel", modal) == .control(.cancel))
        #expect(route("confirm", modal) == .ignore(.modalOpen))
        #expect(route("undo", modal) == .ignore(.modalOpen))
        #expect(route("open inbox", modal) == .ignore(.modalOpen))
    }

    @Test func aPendingReplySheetStillTakesConfirm() {
        let reply = VoiceControlSurroundings(isAppActive: true, isModalOpen: true, isReplyPending: true)
        #expect(route("confirm", reply) == .control(.confirm))
    }

    @Test func inFrontControlWordsAndCommandsRun() {
        let front = VoiceControlSurroundings(isAppActive: true)
        #expect(route("undo", front) == .control(.undo))
        #expect(route("open inbox", front) == .command("open inbox"))
    }
}

@MainActor
struct VoiceControlAvailabilityTests {
    @Test func safeModeBlocksVoiceControlAndResumeAllNeverOpensTheMicrophone() async {
        let context = LaunchContext(decision: LaunchVerdict.decide(records: [], crashes: []), isSafeModeRequested: true)
        let startup = StartupSequence(context: context, session: .untracked)
        let supervisor = FeatureSupervisor(startup: startup, environment: SupervisorEnvironment(appVersion: ""))
        let control = ControlHarness()
        let mode = VoiceControlMode(
            session: control.session, environment: VoiceControlEnvironment(supervisor: supervisor, clock: control.clock.voiceClock))
        await startup.run([StartupStep(feature: .voiceControl) {}])
        mode.start()
        #expect(!mode.isAvailable)
        #expect(control.session.state == .off)
        await supervisor.resumeAll()
        #expect(mode.isAvailable)
        #expect(control.session.state == .off)
        #expect(control.capture.starts.withLock { $0 } == 0)
    }

    @Test func theIdleLimitDefaultsToFiveMinutesAndIsClamped() throws {
        let defaults = try #require(UserDefaults(suiteName: "voice-control-\(UUID().uuidString)"))
        let preferences = VoiceControlPreferences(userDefaults: defaults)
        #expect(preferences.idleLimit == .seconds(300))
        defaults.set(0, forKey: VoiceControlPreferences.idleLimitKey)
        #expect(preferences.idleLimit == .seconds(60))
        defaults.set(999, forKey: VoiceControlPreferences.idleLimitKey)
        #expect(preferences.idleLimit == .seconds(1800))
    }
}
