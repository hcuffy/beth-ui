import Synchronization
import Testing

@testable import BethCore

private final class GatedPermissions: VoicePermissionProviding {
    enum Step {
        case current
        case request
    }

    private let gate = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let held: Mutex<Step?>
    let currentCalls = Mutex(0)
    let requestCalls = Mutex(0)

    init(holding step: Step?) {
        held = Mutex(step)
    }

    var isSuspended: Bool { gate.withLock { $0 != nil } }

    func finish() {
        gate.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    func current() async -> VoicePermissions {
        currentCalls.withLock { $0 += 1 }
        await pause(at: .current)
        let isAsked = requestCalls.withLock { $0 } > 0
        let status: VoicePermissionStatus = isAsked ? .granted : .notDetermined
        return VoicePermissions(microphone: status, speechRecognition: status)
    }

    func request() async -> VoicePermissions {
        requestCalls.withLock { $0 += 1 }
        await pause(at: .request)
        return VoicePermissions(microphone: .granted, speechRecognition: .granted)
    }

    private func pause(at step: Step) async {
        let isHeld = held.withLock {
            guard $0 == step else { return false }
            $0 = nil
            return true
        }
        guard isHeld else { return }
        await withCheckedContinuation { continuation in gate.withLock { $0 = continuation } }
    }
}

@MainActor
struct VoiceSessionCancelPermissionTests {
    private let capture = FakeCapture()

    private func session(_ permissions: GatedPermissions) -> VoiceSession {
        VoiceSession(
            permissions: permissions, capture: capture,
            configuration: VoiceSessionConfiguration(language: .english, clock: FakeClock().voiceClock))
    }

    @Test func cancellingWhilePermissionsAreReadNeverPrompts() async {
        let permissions = GatedPermissions(holding: .current)
        let voice = session(permissions)
        voice.press()
        #expect(await waitUntil { permissions.isSuspended })
        await voice.cancel()
        permissions.finish()
        await voice.waitUntilSettled()
        #expect(voice.phase == .idle)
        #expect(permissions.requestCalls.withLock { $0 } == 0)
        voice.press()
        await voice.waitUntilSettled()
        #expect(permissions.requestCalls.withLock { $0 } == 1)
        #expect(capture.starts.withLock { $0 } == 1)
        #expect(voice.phase == .listening)
        await voice.cancel()
    }

    @Test func cancellingWhileThePromptIsOpenStaysIdle() async {
        let permissions = GatedPermissions(holding: .request)
        let voice = session(permissions)
        voice.press()
        #expect(await waitUntil { permissions.isSuspended })
        await voice.cancel()
        permissions.finish()
        await voice.waitUntilSettled()
        #expect(voice.phase == .idle)
        #expect(capture.starts.withLock { $0 } == 0)
    }

    @Test func cancellingBeforeTheStartRunsNeverReadsPermissions() async {
        let permissions = GatedPermissions(holding: nil)
        let voice = session(permissions)
        voice.press()
        await voice.cancel()
        await voice.waitUntilSettled()
        #expect(permissions.currentCalls.withLock { $0 } == 0)
        #expect(voice.phase == .idle)
    }
}
