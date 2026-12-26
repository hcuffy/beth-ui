import Foundation
import Observation

@MainActor
@Observable
public final class VoiceControlSession {
    public static let supportedLanguageCodes: Set<String> = ["en", "de"]

    public private(set) var state: VoiceControlState = .off
    public private(set) var transcript = ""
    public private(set) var level: Double = 0
    public var language: SpeechLanguage
    public var contextualStrings: [String] = []

    @ObservationIgnored public var onUtterance: ((VoiceUtterance) -> Void)?
    @ObservationIgnored private let permissions: any VoicePermissionProviding
    @ObservationIgnored private let capture: any ContinuousSpeechCapturing
    @ObservationIgnored private let clock: VoiceClock
    @ObservationIgnored private var endpointer = UtteranceEndpointer()
    @ObservationIgnored private var timeline = VoiceAudioTimeline()
    @ObservationIgnored private var heartbeat: MicrophoneHeartbeat
    @ObservationIgnored private var suspensions: [VoiceSuspension] = []
    @ObservationIgnored private var waiting: VoiceControlState = .listening
    @ObservationIgnored private var utteranceCount = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var consumeTask: Task<Void, Never>?
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var finalizeTask: Task<Void, Never>?

    public init(
        permissions: any VoicePermissionProviding, capture: any ContinuousSpeechCapturing, configuration: VoiceSessionConfiguration
    ) {
        self.permissions = permissions
        self.capture = capture
        language = configuration.language
        clock = configuration.clock
        heartbeat = MicrophoneHeartbeat(now: configuration.clock.now())
    }

    public func start() {
        switch state {
        case .off, .failed: break
        default: return
        }
        waiting = .listening
        if let suspension = suspensions.last {
            state = .suspended(suspension)
        } else {
            open()
        }
    }

    public func stop() {
        halt(.off)
    }

    public func suspend(_ suspension: VoiceSuspension) {
        if !suspensions.contains(suspension) { suspensions.append(suspension) }
        switch state {
        case .off, .failed: return
        default: break
        }
        if case .suspended = state {
            state = .suspended(suspension)
            return
        }
        release()
        state = .suspended(suspension)
    }

    public func resume(_ suspension: VoiceSuspension) {
        suspensions.removeAll { $0 == suspension }
        guard case .suspended = state else { return }
        if let remaining = suspensions.last {
            state = .suspended(remaining)
        } else {
            open()
        }
    }

    public func finishDeciding(_ utterance: Int, needsConfirmation: Bool) {
        guard waiting == .deciding, utterance == utteranceCount else { return }
        settle(needsConfirmation ? .confirming : .listening)
    }

    public func finishConfirming() {
        guard waiting == .confirming else { return }
        settle(.listening)
    }

    public func waitUntilSettled() async {
        await work?.value
    }

    public func tick() {
        guard state.isCapturing else { return }
        let now = clock.now()
        if heartbeat.isDead(at: now) {
            halt(.failed(.microphoneStopped))
            return
        }
        if timeline.isDraining {
            if timeline.finishDraining(at: now) {
                endpointer.reset()
                finalize()
            }
            return
        }
        guard state != .deciding else { return }
        switch endpointer.poll(at: now) {
        case .finalize:
            finalize()
        case .turn(let text):
            deliver(text)
        case .discard:
            markBoundary()
            transcript = ""
            if state == .hearing { state = .listening }
        case nil:
            break
        }
    }

    private func finalize() {
        finalizeTask = Task { [capture] in
            guard !Task.isCancelled else { return }
            await capture.finalize()
        }
    }

    private func deliver(_ text: String) {
        transcript = text
        utteranceCount += 1
        settle(.deciding)
        onUtterance?(VoiceUtterance(number: utteranceCount, text: text))
    }

    private func settle(_ next: VoiceControlState) {
        waiting = next
        endpointer.reset()
        guard state.isCapturing else { return }
        markBoundary()
        state = next
    }

    private func markBoundary() {
        if timeline.markBoundary(at: clock.now()) { finalize() }
    }

    private func open() {
        guard Self.supportedLanguageCodes.contains(language.languageCode) else {
            state = .failed(.languageUnsupported(language))
            return
        }
        state = .starting
        generation += 1
        let current = generation
        enqueue { [weak self] in await self?.begin(current) }
    }

    private func begin(_ current: Int) async {
        var permission = await permissions.current()
        if permission.access == .needsPrompt { permission = await permissions.request() }
        guard current == generation else { return }
        if let refusal = permission.listeningError {
            halt(.failed(refusal))
            return
        }
        do {
            let events = try await capture.start(language: language, contextualStrings: contextualStrings)
            guard current == generation else {
                await capture.stop()
                return
            }
            listen(to: events, generation: current)
        } catch {
            guard current == generation else { return }
            halt(.failed(error))
        }
    }

    private func listen(to events: AsyncStream<VoiceCaptureEvent>, generation current: Int) {
        heartbeat = MicrophoneHeartbeat(now: clock.now())
        endpointer.reset()
        timeline = VoiceAudioTimeline()
        if waiting == .confirming { timeline.startDraining(at: clock.now()) }
        state = waiting
        consumeTask = Task { [weak self] in
            for await event in events {
                guard self?.generation == current else { return }
                self?.handle(event)
            }
            guard self?.generation == current else { return }
            self?.halt(.failed(.microphoneStopped))
        }
        watchTask = Task { [weak self, clock] in
            while (try? await clock.sleep()) != nil, self != nil {
                self?.tick()
            }
        }
    }

    private func handle(_ event: VoiceCaptureEvent) {
        switch event {
        case .level(let value):
            heartbeat.beat(at: clock.now())
            level = value
            endpointer.hear(level: value, at: clock.now())
            timeline.hear(level: value, at: clock.now())
        case .position(let position):
            timeline.advance(to: position)
        case .transcript(let text, let isFinal, let audio):
            guard state != .deciding, let heard = timeline.admitted(text, isFinal: isFinal, audio: audio) else { return }
            endpointer.receive(heard, isFinal: isFinal, at: clock.now())
            transcript = endpointer.text
            if state == .listening, endpointer.isHearing { state = .hearing }
        case .ended(let error):
            halt(.failed(error))
        }
    }

    private func halt(_ next: VoiceControlState) {
        release()
        waiting = .listening
        state = next
    }

    private func release() {
        generation += 1
        consumeTask?.cancel()
        watchTask?.cancel()
        finalizeTask?.cancel()
        endpointer.reset()
        transcript = ""
        level = 0
        enqueue { [capture] in await capture.stop() }
    }

    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = work
        work = Task {
            await previous?.value
            await operation()
        }
    }
}
