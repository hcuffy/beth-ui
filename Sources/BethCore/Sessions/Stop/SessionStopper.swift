import Foundation

public enum SessionStopOutcome: Sendable, Equatable {
    case stopped(wasForced: Bool)
    case failed(String)
}

public struct SessionStopTiming: Sendable, Equatable {
    public var gracePeriod: Duration
    public var forcePeriod: Duration
    public var pollInterval: Duration

    public static let standard = SessionStopTiming(gracePeriod: .seconds(3), forcePeriod: .seconds(1), pollInterval: .milliseconds(250))

    public init(gracePeriod: Duration, forcePeriod: Duration, pollInterval: Duration) {
        self.gracePeriod = gracePeriod
        self.forcePeriod = forcePeriod
        self.pollInterval = pollInterval
    }
}

public struct SessionStopper: Sendable {
    public static let startTolerance: TimeInterval = 3

    private let lookup: any ProcessLookup
    private let signaler: any ProcessSignaling
    private let timing: SessionStopTiming
    private let sleep: @Sendable (Duration) async -> Void
    private let now: @Sendable () -> Date

    public init(
        lookup: any ProcessLookup, signaler: any ProcessSignaling = SystemProcessSignaler(), timing: SessionStopTiming = .standard,
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.lookup = lookup
        self.signaler = signaler
        self.timing = timing
        self.sleep = sleep
        self.now = { Date() }
    }

    public func stop(session: IndexedSession, among sessions: [IndexedSession]) async -> SessionStopOutcome {
        let detected = await lookup.detectProcesses(now: now())
        switch SessionStopPlanner.plan(session: session, processes: detected, sessions: sessions) {
        case .unavailable(let reason): return .failed(reason.message)
        case .process(let process): return await end(process)
        }
    }

    private enum Presence {
        case same
        case gone
        case unknown
    }

    private struct Observation {
        var lastConfirmed = Presence.same
        var lastWasUnknown = false
    }

    private func end(_ process: ClaudeProcess) async -> SessionStopOutcome {
        guard await presence(of: process) == .same else {
            return .failed("Beth could not confirm which process this is. Nothing was stopped.")
        }
        switch signaler.send(.terminate, to: process.pid) {
        case .noSuchProcess: return .stopped(wasForced: false)
        case .denied: return .failed("macOS did not allow Beth to stop this process.")
        case .delivered: break
        }
        var observation = Observation()
        if await waitUntilGone(process, for: timing.gracePeriod, observation: &observation) { return .stopped(wasForced: false) }
        let recheck = await presence(of: process)
        if recheck == .gone { return .stopped(wasForced: false) }
        guard observation.lastConfirmed == .same else { return .failed("Beth could not check the process any more. It was not forced to stop.") }
        switch signaler.send(.kill, to: process.pid) {
        case .noSuchProcess: return .stopped(wasForced: false)
        case .denied: return .failed("macOS did not allow Beth to stop this process.")
        case .delivered: break
        }
        if await waitUntilGone(process, for: timing.forcePeriod, observation: &observation) { return .stopped(wasForced: true) }
        return .failed(observation.lastWasUnknown ? "Beth could not confirm that the session exited." : "The session did not exit.")
    }

    private func waitUntilGone(_ process: ClaudeProcess, for period: Duration, observation: inout Observation) async -> Bool {
        var waited = Duration.zero
        while waited < period {
            await sleep(timing.pollInterval)
            waited += timing.pollInterval
            let current = await presence(of: process)
            if current == .gone { return true }
            observation.lastWasUnknown = current == .unknown
            if current != .unknown { observation.lastConfirmed = current }
        }
        return false
    }

    private func presence(of expected: ClaudeProcess) async -> Presence {
        switch await lookup.process(pid: expected.pid, now: now()) {
        case .failed: return .unknown
        case .absent: return .gone
        case .found(let current):
            let isSame =
                ProcessListParser.isClaudeCommand(current.arguments)
                && abs(current.startedAt.timeIntervalSince(expected.startedAt)) <= Self.startTolerance
            return isSame ? .same : .gone
        }
    }
}
