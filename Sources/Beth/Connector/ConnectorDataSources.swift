import BethCore
import Foundation

struct ConnectorDependencies {
    let sessions: SessionsStore
    let calendar: CalendarStore
    let inbox: InboxContext
    let tmetric: TMetricStore
    let connectionStatus: ConnectionStatus
    let localTasks: LocalTasksStore
    let gate: ConnectorApprovalGate
}

extension ConnectorDataSource {
    init(_ dependencies: ConnectorDependencies) {
        self.init(
            liveSessions: { dependencies.sessions.liveSessions },
            today: { ConnectorDataSource.todayInput(dependencies) },
            writes: ConnectorWriteActions(
                approve: { request in await dependencies.gate.requestApproval(tool: request.tool, summary: request.summary) },
                addTask: { draft throws(LocalTaskError) in try dependencies.localTasks.add(draft) }))
    }

    @MainActor
    private static func todayInput(_ dependencies: ConnectorDependencies) -> ConnectorTodayInput {
        let now = Date()
        let services = dependencies.connectionStatus.services
        let calendar = dependencies.calendar
        let agenda = services.hasCalendar && calendar.accessState == .granted ? calendar.agenda : nil
        let tmetric = dependencies.tmetric
        let timer = services.hasTMetric && tmetric.hasLoadedTimer ? ConnectorTimerInfo(timer: tmetric.timer, now: now) : nil
        return ConnectorTodayInput(now: now, agenda: agenda, entries: dependencies.inbox.entries, timer: timer)
    }
}
