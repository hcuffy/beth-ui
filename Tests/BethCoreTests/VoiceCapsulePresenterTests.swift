import Foundation
import Synchronization
import Testing

@testable import BethCore

private struct ReadyPermissions: VoicePermissionProviding {
    func current() async -> VoicePermissions { VoicePermissions(microphone: .granted, speechRecognition: .granted) }
    func request() async -> VoicePermissions { await current() }
}

private final class ScriptedCapture: SpeechCapturing {
    private let continuation = Mutex<AsyncStream<VoiceCaptureEvent>.Continuation?>(nil)

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        continuation.yield(.transcript("open inbox", isFinal: true))
        self.continuation.withLock { $0 = continuation }
        return stream
    }

    func stop() async {
        continuation.withLock { $0?.finish() }
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {}
}

@MainActor
private final class Harness {
    let session = VoiceSession(
        permissions: ReadyPermissions(), capture: ScriptedCapture(),
        configuration: VoiceSessionConfiguration(language: .english, clock: FakeClock().voiceClock))
    let confirmations = VoiceConfirmationStore()
    var events: [String] = []
    var onReview: () -> Void = {}
    private var presenter: VoiceCapsulePresenter?

    func start(autoDismisses: Bool = true) {
        let presenter = VoiceCapsulePresenter(session: session, confirmations: confirmations) {
            if !autoDismisses { try await Task.sleep(for: .seconds(3600)) }
        }
        presenter.start(
            VoiceCapsulePresenter.Surface(
                handleReview: { [weak self] _ in
                    self?.session.dismiss()
                    self?.onReview()
                    return true
                },
                show: { [weak self] takesKeyFocus in self?.events.append(takesKeyFocus ? "showKey" : "show") },
                hide: { [weak self] in self?.events.append("hide") }))
        self.presenter = presenter
    }

    func speak() async {
        session.press()
        await wait { self.session.phase == .listening }
        session.release()
    }

    func wait(for condition: () -> Bool) async {
        for _ in 0..<2000 where !condition() {
            try? await Task.sleep(for: .milliseconds(1))
        }
    }
}

@MainActor
struct VoiceCapsulePresenterTests {
    @Test func aSilentCommandHidesTheCapsule() async {
        let harness = Harness()
        harness.start()
        await harness.speak()
        await harness.wait { harness.events.last == "hide" }
        #expect(harness.session.phase == .idle)
        #expect(harness.events.last == "hide")
    }

    @Test func aNoticeFromTheReviewHandlerIsDismissed() async {
        let harness = Harness()
        harness.onReview = { [weak harness] in harness?.session.announce("Nothing to undo.") }
        harness.start()
        await harness.speak()
        await harness.wait { harness.events.last == "hide" }
        #expect(harness.session.phase == .idle)
        #expect(harness.events.last == "hide")
    }

    @Test func voiceControlNoticesAndCardsNeverTakeKeyFocus() async {
        let harness = Harness()
        harness.start(autoDismisses: false)
        harness.confirmations.isHandsFree = true
        harness.confirmations.request(.action(.setFocus(true)), effect: "Effect", utterance: 1)
        await harness.wait { !harness.events.isEmpty }
        harness.session.announce("A notice")
        await harness.wait { harness.events.count >= 2 }
        harness.confirmations.cancel()
        await harness.wait { harness.events.count >= 3 }
        #expect(!harness.events.isEmpty)
        #expect(!harness.events.contains("showKey"))
    }

    @Test func refreshesNeverTakeKeyFocusAgain() async {
        let harness = Harness()
        harness.start(autoDismisses: false)
        harness.confirmations.request(.action(.setFocus(true)), effect: "Effect", utterance: 1)
        await harness.wait { !harness.events.isEmpty }
        harness.session.announce("A notice")
        await harness.wait { harness.events.count >= 2 }
        harness.session.dismiss()
        await harness.wait { harness.events.count >= 3 }
        #expect(harness.events == ["showKey", "show", "show"])
    }
}
