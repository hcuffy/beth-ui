import Foundation
import Observation

@MainActor
@Observable
public final class VoiceSession {
    public private(set) var phase: VoicePhase = .idle
    public private(set) var transcript = ""
    public private(set) var level: Double = 0
    public var language: SpeechLanguage
    @ObservationIgnored public private(set) var generation = 0

    @ObservationIgnored private let permissions: any VoicePermissionProviding
    @ObservationIgnored private let capture: any SpeechCapturing
    @ObservationIgnored private let clock: VoiceClock
    @ObservationIgnored private var heartbeat: MicrophoneHeartbeat
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var finalSegments: [String] = []
    @ObservationIgnored private var volatileSegment = ""
    @ObservationIgnored private var endRequested = false
    @ObservationIgnored private var endError: VoiceError?
    @ObservationIgnored private var consumeTask: Task<Void, Never>?
    @ObservationIgnored private var startTask: Task<Void, Never>?
    @ObservationIgnored private var endTask: Task<Void, Never>?
    @ObservationIgnored private var isStarting = false

    public convenience init(permissions: any VoicePermissionProviding, capture: any SpeechCapturing, language: SpeechLanguage) {
        self.init(permissions: permissions, capture: capture, configuration: VoiceSessionConfiguration(language: language))
    }

    public init(permissions: any VoicePermissionProviding, capture: any SpeechCapturing, configuration: VoiceSessionConfiguration) {
        self.permissions = permissions
        self.capture = capture
        language = configuration.language
        clock = configuration.clock
        heartbeat = MicrophoneHeartbeat(now: configuration.clock.now())
    }

    public func press() {
        guard !phase.isBusy, !isStarting else { return }
        isStarting = true
        endRequested = false
        resetTranscript()
        let pressed = generation
        startTask = Task { [weak self] in
            await self?.begin(generation: pressed)
            self?.isStarting = false
        }
    }

    public func press(ifCurrent expected: Int) {
        guard expected == generation else { return }
        press()
    }

    public func release() {
        endRequested = true
        endTask = Task { [weak self] in await self?.end() }
    }

    public func waitUntilSettled() async {
        await startTask?.value
        await endTask?.value
    }

    private func begin(generation started: Int) async {
        guard started == generation else { return }
        var wasPrompted = false
        var current = await permissions.current()
        guard started == generation else { return }
        if current.access == .needsPrompt {
            wasPrompted = true
            phase = .requestingPermission
            current = await permissions.request()
        }
        guard started == generation else { return }
        switch current.access {
        case .blocked(let block):
            phase = .blocked(block)
            return
        case .needsPrompt:
            phase = .notice("Voice needs microphone and speech recognition access before it can listen.")
            return
        case .ready:
            break
        }
        if endRequested {
            phase = wasPrompted ? .notice("Voice is ready. Hold the key and speak.") : .idle
            return
        }
        await startCapture(generation: started)
    }

    private func end() async {
        endRequested = true
        guard phase == .listening else { return }
        phase = .finishing
        watchTask?.cancel()
        let ending = generation
        await capture.stop()
        await consumeTask?.value
        guard ending == generation else { return }
        consumeTask = nil
        finish()
    }

    public func cancel() async {
        generation += 1
        endRequested = true
        consumeTask?.cancel()
        consumeTask = nil
        watchTask?.cancel()
        resetTranscript()
        phase = .idle
        await capture.stop()
    }

    public func announce(_ text: String) {
        guard !phase.isBusy, !isStarting else { return }
        phase = .notice(text)
    }

    public func dismiss() {
        guard !phase.isBusy else { return }
        resetTranscript()
        phase = .idle
    }

    public func installModel() async {
        guard case .needsModel(let missing) = phase else { return }
        phase = .installingModel(missing)
        do {
            try await capture.installModel(for: missing)
            phase = .notice("The \(missing.title) speech model is installed. Hold the key and speak.")
        } catch {
            phase = .failed(error.message)
        }
    }

    private func startCapture(generation started: Int) async {
        phase = .preparing
        do {
            let events = try await capture.start(language: language)
            guard started == generation else {
                await capture.stop()
                return
            }
            phase = .listening
            startWatching()
            consumeTask = Task { [weak self] in
                for await event in events {
                    guard !Task.isCancelled else { break }
                    if case .ended(let error) = event { await self?.stopEarly(error) } else { self?.handle(event) }
                }
                guard !Task.isCancelled, self?.phase == .listening else { return }
                await self?.stopEarly(.microphoneStopped)
            }
            if endRequested { await end() }
        } catch {
            guard started == generation else { return }
            if case .modelNotInstalled(let missing) = error {
                phase = .needsModel(missing)
            } else {
                phase = .failed(error.message)
            }
        }
    }

    public func checkMicrophone() async {
        guard phase == .listening, heartbeat.isDead(at: clock.now()) else { return }
        await stopEarly(.microphoneStopped)
    }

    private func startWatching() {
        heartbeat = MicrophoneHeartbeat(now: clock.now())
        watchTask?.cancel()
        watchTask = Task { [weak self, clock] in
            while (try? await clock.sleep()) != nil, self != nil {
                await self?.checkMicrophone()
            }
        }
    }

    private func stopEarly(_ error: VoiceError) async {
        if phase == .finishing { endError = error }
        guard phase == .listening else { return }
        phase = .failed(error.message)
        level = 0
        watchTask?.cancel()
        consumeTask?.cancel()
        consumeTask = nil
        await capture.stop()
    }

    private func handle(_ event: VoiceCaptureEvent) {
        switch event {
        case .level(let value):
            heartbeat.beat(at: clock.now())
            level = value
        case .transcript(let text, let isFinal, _):
            if isFinal {
                if !text.isEmpty { finalSegments.append(text) }
                volatileSegment = ""
            } else {
                volatileSegment = text
            }
            transcript = (finalSegments + [volatileSegment]).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                .joined(separator: " ")
        case .position, .ended:
            break
        }
    }

    private func finish() {
        level = 0
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            phase = .notice("I did not hear anything.")
        } else if let endError {
            resetTranscript()
            phase = .failed(endError.message)
        } else {
            phase = .review(text)
        }
    }

    private func resetTranscript() {
        finalSegments = []
        volatileSegment = ""
        transcript = ""
        level = 0
        endError = nil
    }
}
