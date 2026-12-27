import Synchronization
import Testing

@testable import BethCore

private final class GatedEngine: SpeechCapturing {
    private let gate = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let startFailure: VoiceError?
    let starts = Mutex(0)
    let stops = Mutex(0)
    let installs = Mutex(0)

    private let stopGate = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let holdsStart: Bool
    private let holdsStop: Bool

    init(startFailure: VoiceError? = nil, holdsStart: Bool = true, holdsStop: Bool = false) {
        self.startFailure = startFailure
        self.holdsStart = holdsStart
        self.holdsStop = holdsStop
    }

    var isStopSuspended: Bool { stopGate.withLock { $0 != nil } }

    func finishStop() {
        stopGate.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    var isStartSuspended: Bool { gate.withLock { $0 != nil } }

    func finishStart() {
        gate.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        starts.withLock { $0 += 1 }
        if holdsStart { await withCheckedContinuation { continuation in gate.withLock { $0 = continuation } } }
        if let startFailure { throw startFailure }
        return AsyncStream { continuation in
            continuation.yield(.level(1))
            continuation.finish()
        }
    }

    func stop() async {
        let count = stops.withLock {
            $0 += 1
            return $0
        }
        if holdsStop, count == 1 { await withCheckedContinuation { continuation in stopGate.withLock { $0 = continuation } } }
    }

    func installModel(for language: SpeechLanguage) async throws(VoiceError) {
        installs.withLock { $0 += 1 }
    }
}

struct SpeechCaptureRouterTests {
    private func router(_ primary: GatedEngine, _ fallback: GatedEngine, isSupported: Bool = true) -> SpeechCaptureRouter {
        SpeechCaptureRouter(
            engines: SpeechCaptureEngines(primary: primary, fallback: fallback, primarySupports: { _ in isSupported }))
    }

    private func events(_ stream: AsyncStream<VoiceCaptureEvent>?) async -> [VoiceCaptureEvent] {
        var received: [VoiceCaptureEvent] = []
        guard let stream else { return received }
        for await event in stream { received.append(event) }
        return received
    }

    @Test func stopDuringStartStopsTheEngineAsSoonAsItStarted() async {
        let primary = GatedEngine()
        let router = router(primary, GatedEngine())
        let start = Task { try? await router.start(language: .english) }
        #expect(await waitUntil { primary.isStartSuspended })
        await router.stop()
        primary.finishStart()
        #expect(await events(start.value).isEmpty)
        #expect(primary.stops.withLock { $0 } == 1)
        await router.stop()
        #expect(primary.stops.withLock { $0 } == 1)
    }

    @Test func aStoppedStartNeverReachesTheFallback() async {
        let primary = GatedEngine(startFailure: .onDeviceUnavailable(.english))
        let fallback = GatedEngine(holdsStart: false)
        let router = router(primary, fallback)
        let start = Task { try? await router.start(language: .english) }
        #expect(await waitUntil { primary.isStartSuspended })
        await router.stop()
        primary.finishStart()
        #expect(await events(start.value).isEmpty)
        #expect(fallback.starts.withLock { $0 } == 0)
    }

    @Test func stopDuringAFallbackStartStopsTheFallback() async {
        let primary = GatedEngine(startFailure: .languageUnsupported(.english))
        let fallback = GatedEngine()
        let router = router(primary, fallback)
        let start = Task { try? await router.start(language: .english) }
        #expect(await waitUntil { primary.isStartSuspended })
        primary.finishStart()
        #expect(await waitUntil { fallback.isStartSuspended })
        await router.stop()
        fallback.finishStart()
        #expect(await events(start.value).isEmpty)
        #expect(fallback.stops.withLock { $0 } == 1)
    }

    @Test func stopWhileThePreviousEngineIsStillStoppingStartsNothing() async {
        let primary = GatedEngine(holdsStart: false, holdsStop: true)
        let router = router(primary, GatedEngine(holdsStart: false))
        _ = try? await router.start(language: .english)
        let restart = Task { try? await router.start(language: .english) }
        #expect(await waitUntil { primary.isStopSuspended })
        await router.stop()
        primary.finishStop()
        #expect(await events(restart.value).isEmpty)
        #expect(primary.starts.withLock { $0 } == 1)
    }

    @Test func anUninterruptedStartKeepsTheEngineUntilStopped() async {
        let primary = GatedEngine()
        let router = router(primary, GatedEngine())
        let start = Task { try? await router.start(language: .english) }
        #expect(await waitUntil { primary.isStartSuspended })
        primary.finishStart()
        #expect(await events(start.value) == [.level(1)])
        #expect(primary.stops.withLock { $0 } == 0)
        await router.stop()
        #expect(primary.stops.withLock { $0 } == 1)
    }

    @Test func installingGoesToTheEngineThatSupportsTheLanguage() async throws {
        let primary = GatedEngine()
        let fallback = GatedEngine()
        try await router(primary, fallback).installModel(for: .german)
        try await router(primary, fallback, isSupported: false).installModel(for: .german)
        #expect(primary.installs.withLock { $0 } == 1)
        #expect(fallback.installs.withLock { $0 } == 1)
    }
}
