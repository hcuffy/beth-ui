import Observation

public struct VoiceControlEnvironment {
    public var supervisor: FeatureSupervisor
    public var clock: VoiceClock
    public var idleLimit: Duration

    public init(supervisor: FeatureSupervisor, clock: VoiceClock = VoiceClock(), idleLimit: Duration = .seconds(300)) {
        self.supervisor = supervisor
        self.clock = clock
        self.idleLimit = idleLimit
    }
}

@MainActor
@Observable
public final class VoiceControlMode {
    public let session: VoiceControlSession
    public private(set) var heard = ""
    public private(set) var matched = ""

    @ObservationIgnored public var isEnabledBySettings: () -> Bool = { true }
    @ObservationIgnored public var isPushToTalkIdle: () -> Bool = { true }
    @ObservationIgnored public var prepare: () -> Void = {}
    @ObservationIgnored public var onStop: () -> Void = {}
    @ObservationIgnored public var onUtterance: ((VoiceUtterance) -> Void)?
    @ObservationIgnored public var idleLimit: Duration
    @ObservationIgnored private let supervisor: FeatureSupervisor
    @ObservationIgnored private let clock: VoiceClock
    @ObservationIgnored private var gate = SpeechGate()
    @ObservationIgnored private var matchedAt: SuspendingClock.Instant
    @ObservationIgnored private var hasReported = false
    @ObservationIgnored private var watchTask: Task<Void, Never>?

    public init(session: VoiceControlSession, environment: VoiceControlEnvironment) {
        self.session = session
        supervisor = environment.supervisor
        clock = environment.clock
        idleLimit = environment.idleLimit
        matchedAt = environment.clock.now()
        session.onUtterance = { [weak self] utterance in self?.receive(utterance) }
    }

    public var isAvailable: Bool { isEnabledBySettings() && supervisor.isAllowed(.voiceControl) }

    public var isOn: Bool {
        switch session.state {
        case .off, .failed: false
        case .starting, .listening, .hearing, .deciding, .confirming, .suspended: true
        }
    }

    public func toggle() {
        if isOn { stop() } else { start() }
    }

    public func start() {
        guard isAvailable, !isOn else { return }
        prepare()
        heard = ""
        matched = ""
        hasReported = false
        matchedAt = clock.now()
        openGate()
        if isPushToTalkIdle() {
            session.resume(.pushToTalk)
        } else {
            session.suspend(.pushToTalk)
        }
        session.start()
        watch()
    }

    public func stop() {
        let wasRunning = session.state != .off
        watchTask?.cancel()
        session.stop()
        if wasRunning { onStop() }
    }

    public func useLanguage(_ language: SpeechLanguage) {
        guard session.language != language else { return }
        stop()
        session.language = language
    }

    public func yieldMicrophone() async {
        session.suspend(.pushToTalk)
        await session.waitUntilSettled()
    }

    public func speechBegan(_ utterance: ObjectIdentifier) {
        gate.began(utterance)
        session.suspend(.speaking)
    }

    public func speechEnded(_ utterance: ObjectIdentifier) {
        gate.ended(utterance, at: clock.now())
    }

    public func noteResult(_ label: String?) {
        guard let label else {
            matched = "No command matched."
            return
        }
        matched = label
        matchedAt = clock.now()
    }

    public func noteUnmatched(_ message: String) {
        matched = message
    }

    public func tick() {
        guard session.state != .off else { return }
        if isOn, matchedAt.duration(to: clock.now()) >= idleLimit || !isAvailable {
            stop()
            return
        }
        openGate()
        if isPushToTalkIdle() { session.resume(.pushToTalk) }
        reportHealth()
    }

    private func openGate() {
        if gate.open(at: clock.now()) { session.resume(.speaking) }
    }

    private func reportHealth() {
        switch session.state {
        case .failed(let error):
            guard !hasReported else { return }
            hasReported = true
            if error.isFault { supervisor.report(error, for: .voiceControl) }
        case .listening:
            supervisor.reportSuccess(for: .voiceControl)
        default:
            break
        }
    }

    private func receive(_ utterance: VoiceUtterance) {
        heard = utterance.text
        matched = ""
        onUtterance?(utterance)
    }

    private func watch() {
        watchTask?.cancel()
        watchTask = Task { [weak self, clock] in
            while (try? await clock.sleep()) != nil, self != nil {
                self?.tick()
            }
        }
    }
}
