import Foundation

public enum InboxGroup: String, CaseIterable, Identifiable, Sendable {
    case agents
    case pipelines
    case reviews
    case pullRequests
    case assignments
    case comments
    case notifications
    case localTasks
    case slack
    case focusReplies

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .agents: "Agents"
        case .pipelines: "Pipelines"
        case .reviews: "Reviews"
        case .pullRequests: "Pull requests"
        case .assignments: "New assignments"
        case .comments: "Comments and mentions"
        case .notifications: "Notifications"
        case .localTasks: "Tasks"
        case .slack: "Slack"
        case .focusReplies: "Waiting for your reply"
        }
    }

    public init(reason: InboxReason) {
        switch reason {
        case .agentNeedsPermission, .agentWaiting: self = .agents
        case .pipelineFailed: self = .pipelines
        case .reviewRequested: self = .reviews
        case .assignedChangeRequest: self = .pullRequests
        case .newAssignment: self = .assignments
        case .newComment: self = .comments
        case .notification: self = .notifications
        case .localTask: self = .localTasks
        case .slackMessage, .slackMention: self = .slack
        case .focusPending: self = .focusReplies
        }
    }

    func phrase(count: Int) -> String {
        let plural = count == 1 ? "" : "s"
        switch self {
        case .agents: return "\(count) agent\(plural) waiting"
        case .pipelines: return "\(count) failed pipeline\(plural)"
        case .reviews: return "\(count) review\(plural)"
        case .pullRequests: return "\(count) pull request\(plural)"
        case .assignments: return "\(count) new assignment\(plural)"
        case .comments: return "\(count) new comment\(plural)"
        case .notifications: return "\(count) notification\(plural)"
        case .localTasks: return "\(count) task\(plural)"
        case .slack: return "\(count) Slack message\(plural)"
        case .focusReplies: return "\(count) waiting for your reply"
        }
    }
}

public struct InboxSection: Identifiable, Equatable, Sendable {
    public var group: InboxGroup
    public var entries: [InboxEntry]

    public var id: String { group.id }
}

public enum InboxSummary {
    public static func sections(_ entries: [InboxEntry]) -> [InboxSection] {
        InboxGroup.allCases.compactMap { group in
            let matching = entries.filter { InboxGroup(reason: $0.reason) == group }
            return matching.isEmpty ? nil : InboxSection(group: group, entries: matching)
        }
    }

    public static func line(_ entries: [InboxEntry]) -> String? {
        let parts = sections(entries).map { $0.group.phrase(count: $0.entries.count) }
        return parts.isEmpty ? nil : "Inbox: " + parts.joined(separator: " · ")
    }

    public static func adjacentId(in entries: [InboxEntry], from currentId: String?, offset: Int) -> String? {
        let ordered = sections(entries).flatMap(\.entries)
        guard !ordered.isEmpty else { return nil }
        guard let currentId, let index = ordered.firstIndex(where: { $0.id == currentId }) else {
            return offset >= 0 ? ordered.first?.id : ordered.last?.id
        }
        return ordered[min(max(index + offset, 0), ordered.count - 1)].id
    }
}
