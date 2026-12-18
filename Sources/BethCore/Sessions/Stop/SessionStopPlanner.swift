import Foundation

public enum StopUnavailableReason: Sendable, Equatable {
    case processListUnavailable
    case processNotFound
    case ambiguousProcess

    public var message: String {
        switch self {
        case .processListUnavailable: "Beth could not read the list of running processes."
        case .processNotFound: "Beth cannot find this session's process."
        case .ambiguousProcess: "Beth cannot tell which of several Claude processes belongs to this session."
        }
    }
}

public enum SessionStopPlan: Sendable, Equatable {
    case process(ClaudeProcess)
    case unavailable(StopUnavailableReason)
}

public enum SessionStopPlanner {
    public static func plan(session: IndexedSession, processes: [ClaudeProcess]?, sessions: [IndexedSession]) -> SessionStopPlan {
        guard let processes else { return .unavailable(.processListUnavailable) }
        let exact = processes.filter { !$0.isFork && $0.resumedSessionId == session.id }
        if !exact.isEmpty { return exact.count == 1 ? .process(exact[0]) : .unavailable(.ambiguousProcess) }
        let claimed = Set(processes.filter { !$0.isFork }.compactMap(\.resumedSessionId))
        let sharing = processes.filter {
            ($0.resumedSessionId == nil || $0.isFork) && $0.cwd == session.summary.cwd && $0.configPath == session.config.path
        }
        guard let earliest = sharing.map(\.startedAt).min() else { return .unavailable(.processNotFound) }
        let newest = sessions.filter {
            $0.summary.cwd == session.summary.cwd && $0.config.path == session.config.path && !claimed.contains($0.id)
                && $0.modified >= earliest.addingTimeInterval(-1)
        }.max { $0.modified < $1.modified }
        guard newest?.id == session.id else { return .unavailable(.processNotFound) }
        return sharing.count == 1 ? .process(sharing[0]) : .unavailable(.ambiguousProcess)
    }
}
