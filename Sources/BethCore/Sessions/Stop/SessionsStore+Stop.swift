import Foundation

public enum StopAvailability: Sendable, Equatable {
    case available
    case unavailable(String)
}

extension SessionsStore {
    public func stopAvailability(for snapshot: SessionSnapshot) -> StopAvailability {
        guard snapshot.isLive else { return .unavailable("This session is not running.") }
        guard let processes else { return .available }
        switch SessionStopPlanner.plan(session: snapshot.session, processes: processes, sessions: sessions) {
        case .process: return .available
        case .unavailable(let reason): return .unavailable(reason.message)
        }
    }

    public func stop(_ snapshot: SessionSnapshot) async -> SessionStopOutcome {
        let outcome = await stopper.stop(session: snapshot.session, among: sessions)
        guard case .stopped = outcome else { return outcome }
        hooks.markClosed(sessionId: snapshot.id, at: now())
        if processes != nil, let detected = await sources.processDetector.detectProcesses(now: now()) { processes = detected }
        recompute()
        return outcome
    }
}
