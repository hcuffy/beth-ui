import Synchronization

@testable import BethCore

final class FakeClock: Sendable {
    private let instant = Mutex(SuspendingClock().now)

    var voiceClock: VoiceClock {
        VoiceClock(now: { self.instant.withLock { $0 } }, sleep: { try await Task.sleep(for: .seconds(3600)) })
    }

    func advance(_ duration: Duration) {
        instant.withLock { $0 = $0.advanced(by: duration) }
    }
}

struct GrantedVoicePermissions: VoicePermissionProviding {
    var value = VoicePermissions(microphone: .granted, speechRecognition: .granted)

    func current() async -> VoicePermissions { value }
    func request() async -> VoicePermissions { value }
}

final class FakeContinuousCapture: ContinuousSpeechCapturing {
    private let continuation = Mutex<AsyncStream<VoiceCaptureEvent>.Continuation?>(nil)
    let startError: VoiceError?
    let starts = Mutex(0)
    let stops = Mutex(0)
    let finalizes = Mutex(0)
    let strings = Mutex<[String]>([])
    let blocksFinalize = Mutex(false)
    private let blocked = Mutex<CheckedContinuation<Void, Never>?>(nil)

    init(startError: VoiceError? = nil) {
        self.startError = startError
    }

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        try await start(language: language, contextualStrings: [])
    }

    func start(language: SpeechLanguage, contextualStrings: [String]) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        starts.withLock { $0 += 1 }
        strings.withLock { $0 = contextualStrings }
        if let startError { throw startError }
        let (stream, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        self.continuation.withLock { $0 = continuation }
        return stream
    }

    func finalize() async {
        finalizes.withLock { $0 += 1 }
        guard blocksFinalize.withLock({ $0 }) else { return }
        await withCheckedContinuation { continuation in blocked.withLock { $0 = continuation } }
    }

    func unblockFinalize() {
        blocked.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    func stop() async {
        stops.withLock { $0 += 1 }
        continuation.withLock { $0?.finish() }
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {}

    func send(_ event: VoiceCaptureEvent) {
        continuation.withLock { _ = $0?.yield(event) }
    }

    func end() {
        continuation.withLock { $0?.finish() }
    }
}

private final class FakeUtterance: Sendable {}

private let fakeUtterances = [FakeUtterance(), FakeUtterance(), FakeUtterance()]

func alert(_ number: Int) -> ObjectIdentifier {
    ObjectIdentifier(fakeUtterances[number])
}
