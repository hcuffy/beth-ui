import Foundation

public enum ConnectorAgentStatus {
    public static func statusName(_ status: AgentStatus) -> String {
        switch status {
        case .working: "working"
        case .waitingForReply: "waiting_for_reply"
        case .needsPermission: "needs_permission"
        case .doneUnseen: "done_unseen"
        case .idle: "idle"
        }
    }

    public static func value(from snapshots: [SessionSnapshot], detail: ConnectorDetail) -> JsonValue {
        let live = snapshots.filter(\.isLive)
        switch detail {
        case .countsOnly:
            var counts: [String: JsonValue] = [:]
            for status in AgentStatus.allCases { counts[statusName(status)] = .number(Double(live.filter { $0.status == status }.count)) }
            return .object(["count": .number(Double(live.count)), "statuses": .object(counts)])
        case .withTitles:
            let agents = live.map { snapshot in
                JsonValue.object([
                    "title": .string(ConnectorText.clean(snapshot.title)),
                    "project": .string(ConnectorText.clean(snapshot.projectName)),
                    "branch": .string(ConnectorText.clean(snapshot.branch)),
                    "status": .string(statusName(snapshot.status)),
                ])
            }
            return .object(["count": .number(Double(agents.count)), "agents": .array(agents)])
        }
    }
}
