import Foundation

public enum InboxReason: String, CaseIterable, Sendable {
    case agentNeedsPermission
    case agentWaiting
    case pipelineFailed
    case reviewRequested
    case assignedChangeRequest
    case newAssignment
    case newComment
    case notification
    case localTask
    case slackMessage
    case slackMention
    case focusPending

    public var rank: Int {
        switch self {
        case .agentNeedsPermission: 0
        case .agentWaiting: 1
        case .pipelineFailed: 2
        case .reviewRequested: 3
        case .assignedChangeRequest, .newAssignment, .newComment, .notification, .localTask: 4
        case .slackMessage, .slackMention, .focusPending: 5
        }
    }
}

public enum InboxContent: Equatable, Sendable {
    case agent(SessionSnapshot)
    case workItem(WorkItem)
    case slack(SlackItem)
    case localTask(LocalTask)
    case focusPending(FocusPendingEntry)
}

public struct InboxEntry: Identifiable, Equatable, Sendable {
    public var id: String
    public var reason: InboxReason
    public var date: Date
    public var revision: String
    public var content: InboxContent

    public init(id: String, reason: InboxReason, date: Date, revision: String, content: InboxContent) {
        self.id = id
        self.reason = reason
        self.date = date
        self.revision = revision
        self.content = content
    }
}

public struct InboxSources: Sendable {
    public var agents: [SessionSnapshot]
    public var workItems: [WorkItem]
    public var slackItems: [SlackItem]
    public var newIssueIds: Set<String>
    public var localTasks: [LocalTask]
    public var unreadAttentionIds: Set<String>
    public var focusPending: [FocusPendingEntry]

    public init(
        agents: [SessionSnapshot], workItems: [WorkItem], slackItems: [SlackItem], newIssueIds: Set<String> = [], localTasks: [LocalTask] = [],
        unreadAttentionIds: Set<String> = [], focusPending: [FocusPendingEntry] = []
    ) {
        self.agents = agents
        self.workItems = workItems
        self.slackItems = slackItems
        self.newIssueIds = newIssueIds
        self.localTasks = localTasks
        self.unreadAttentionIds = unreadAttentionIds
        self.focusPending = focusPending
    }
}

public enum InboxTriageState: Equatable, Codable, Sendable {
    case done(revision: String)
    case snoozed(until: Date)
}

public struct InboxTriageRecord: Equatable, Codable, Sendable {
    public var state: InboxTriageState
    public var recordedAt: Date

    public init(state: InboxTriageState, recordedAt: Date) {
        self.state = state
        self.recordedAt = recordedAt
    }
}

public struct InboxSeenRecord: Equatable, Codable, Sendable {
    public var revision: String
    public var recordedAt: Date

    public init(revision: String, recordedAt: Date) {
        self.revision = revision
        self.recordedAt = recordedAt
    }
}
