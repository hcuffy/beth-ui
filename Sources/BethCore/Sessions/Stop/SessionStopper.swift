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

    private func end(_ process: ClaudeProcess) async -> SessionStopOutcome {
        guard await isStillSame(process) else { return .failed("The process changed before Beth could stop it. Nothing was stopped.") }
        switch signaler.send(.terminate, to: process.pid) {
        case .noSuchProcess: return .stopped(wasForced: false)
        case .denied: return .failed("macOS did not allow Beth to stop this process.")
        case .delivered: break
        }
        if await waitUntilGone(process, for: timing.gracePeriod) { return .stopped(wasForced: false) }
        guard await isStillSame(process) else { return .stopped(wasForced: false) }
        switch signaler.send(.kill, to: process.pid) {
        case .noSuchProcess: return .stopped(wasForced: false)
        case .denied: return .failed("macOS did not allow Beth to stop this process.")
        case .delivered: break
        }
        return await waitUntilGone(process, for: timing.forcePeriod) ? .stopped(wasForced: true) : .failed("The session did not exit.")
    }

    private func waitUntilGone(_ process: ClaudeProcess, for period: Duration) async -> Bool {
        var waited = Duration.zero
        while waited < period {
            await sleep(timing.pollInterval)
            waited += timing.pollInterval
            if !(await isStillSame(process)) { return true }
        }
        return false
    }

    private func isStillSame(_ expected: ClaudeProcess) async -> Bool {
        guard let current = await lookup.process(pid: expected.pid, now: now()) else { return false }
        return ProcessListParser.isClaudeCommand(current.arguments)
            && abs(current.startedAt.timeIntervalSince(expected.startedAt)) <= Self.startTolerance
    }
}
