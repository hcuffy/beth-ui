import Foundation

public struct SessionMergeInput: Sendable {
    public var sessions: [IndexedSession]
    public var hooks: HookStateTable
    public var herdrAgents: [HerdrAgent]
    public var openIds: Set<String>?
    public var now: Date

    public init(sessions: [IndexedSession], hooks: HookStateTable, herdrAgents: [HerdrAgent], openIds: Set<String>?, now: Date) {
        self.sessions = sessions
        self.hooks = hooks
        self.herdrAgents = herdrAgents
        self.openIds = openIds
        self.now = now
    }
}

public enum SessionStatusMerger {
    public static let hookGraceSeconds: TimeInterval = 5
    public static let hookLivenessSeconds: TimeInterval = 120
    public static let recentWriteSeconds: TimeInterval = 15

    public static func merge(_ input: SessionMergeInput) -> [SessionSnapshot] {
        let panes = matchHerdr(input)
        return input.sessions.map { session in
            let hook = input.hooks[session.id]
            let agent = panes.agents[session.id]
            let isAmbiguous = panes.unpaired.contains(session.id)
            let isLive = !isClosed(session, hook: hook) && (agent != nil || isAmbiguous || isOpen(session, hook: hook, input: input))
            let status = isLive ? status(for: session, evidence: (hook, agent), now: input.now) : .idle
            var snapshot = SessionSnapshot(session: session, status: status, isLive: isLive, paneId: agent?.paneId)
            snapshot.isPaneAmbiguous = isLive && panes.ambiguousFolders.contains(session.summary.cwd)
            return snapshot
        }
    }

    private static func isClosed(_ session: IndexedSession, hook: HookSessionState?) -> Bool {
        hook.map { $0.isClosed && session.modified <= $0.date.addingTimeInterval(hookGraceSeconds) } ?? false
    }

    private static func isOpen(_ session: IndexedSession, hook: HookSessionState?, input: SessionMergeInput) -> Bool {
        if input.openIds?.contains(session.id) == true { return true }
        guard let hook, !hook.isClosed else { return false }
        return input.openIds == nil || input.now.timeIntervalSince(hook.date) < hookLivenessSeconds
    }

    private static func status(
        for session: IndexedSession, evidence: (hook: HookSessionState?, agent: HerdrAgent?), now: Date
    ) -> AgentStatus {
        let (hook, agent) = evidence
        if let hook, !hook.isClosed, let status = hook.status, hook.date.addingTimeInterval(hookGraceSeconds) >= session.modified {
            return status
        }
        if let agent { return agent.status }
        if now.timeIntervalSince(session.modified) < recentWriteSeconds { return .working }
        return session.summary.lastActivity == .assistantReply ? .waitingForReply : .idle
    }

    private struct PaneMatch {
        var agents: [String: HerdrAgent] = [:]
        var unpaired = Set<String>()
        var ambiguousFolders = Set<String>()
    }

    private static func matchHerdr(_ input: SessionMergeInput) -> PaneMatch {
        var match = PaneMatch()
        let agents = input.herdrAgents.filter { $0.agent == "claude" }
        for (cwd, group) in Dictionary(grouping: agents, by: \.cwd) {
            let candidates = input.sessions.filter { $0.summary.cwd == cwd }.sorted { left, right in
                let leftOpen = hasOpenEvidence(left, input: input)
                let rightOpen = hasOpenEvidence(right, input: input)
                return leftOpen != rightOpen ? leftOpen : left.modified > right.modified
            }
            let openCount = candidates.filter {
                !isClosed($0, hook: input.hooks[$0.id]) && isOpen($0, hook: input.hooks[$0.id], input: input)
            }.count
            if group.count > 1 || openCount > 1 {
                match.ambiguousFolders.insert(cwd)
                match.unpaired.formUnion(candidates.prefix(group.count).map(\.id))
            } else if let agent = group.first, let session = candidates.first {
                match.agents[session.id] = agent
            }
        }
        return match
    }

    private static func hasOpenEvidence(_ session: IndexedSession, input: SessionMergeInput) -> Bool {
        if input.openIds?.contains(session.id) == true { return true }
        guard let hook = input.hooks[session.id] else { return false }
        return !hook.isClosed
    }
}
