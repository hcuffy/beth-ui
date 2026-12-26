import Foundation

enum InboxRevision {
    static let assigned = "assigned"
}

public enum InboxBuilder {
    public static func entries(_ sources: InboxSources) -> [InboxEntry] {
        let all =
            sources.agents.compactMap(agentEntry) + sources.workItems.compactMap { workItemEntry($0, sources: sources) }
            + sources.slackItems.map(slackEntry) + sources.localTasks.map(localTaskEntry) + sources.focusPending.map(focusPendingEntry)
        let sorted = all.sorted { left, right in
            if left.reason.rank != right.reason.rank { return left.reason.rank < right.reason.rank }
            if left.date != right.date { return left.date > right.date }
            return left.id < right.id
        }
        var seenKeys = Set<String>()
        return sorted.filter { seenKeys.insert(duplicateKey(of: $0)).inserted }
    }

    private static func duplicateKey(of entry: InboxEntry) -> String {
        guard case .workItem(let item) = entry.content else { return entry.id }
        return "task:\(item.source.rawValue):\(item.projectPath ?? ""):\(item.identifier)"
    }

    private static func epoch(_ date: Date) -> Int {
        Int(date.timeIntervalSince1970)
    }

    private static func agentEntry(_ snapshot: SessionSnapshot) -> InboxEntry? {
        guard snapshot.status.needsAttention else { return nil }
        let reason: InboxReason = snapshot.status == .needsPermission ? .agentNeedsPermission : .agentWaiting
        return InboxEntry(
            id: "agent:\(snapshot.id)", reason: reason, date: snapshot.modified,
            revision: "\(snapshot.status.rawValue):\(epoch(snapshot.modified))", content: .agent(snapshot))
    }

    private static func workItemEntry(_ item: WorkItem, sources: InboxSources) -> InboxEntry? {
        guard !item.isDraft else { return nil }
        let unreadIds = sources.unreadAttentionIds.contains(item.id) ? item.attention?.notificationIds.joined(separator: ",") : nil
        let reason: InboxReason
        switch item.kind {
        case .reviewRequest: reason = .reviewRequested
        case .changeRequest: reason = item.checkStatus == .failed ? .pipelineFailed : .assignedChangeRequest
        case .notification:
            return InboxEntry(
                id: "task:\(item.id)", reason: .notification, date: item.updatedAt, revision: "\(epoch(item.updatedAt))",
                content: .workItem(item))
        case .issue:
            return issueEntry(item, sources: sources, unreadIds: unreadIds)
        }
        let revision = "\(epoch(item.updatedAt)):\(item.checkStatus?.rawValue ?? "none")" + (unreadIds.map { ":\($0)" } ?? "")
        return InboxEntry(id: "task:\(item.id)", reason: reason, date: item.updatedAt, revision: revision, content: .workItem(item))
    }

    private static func issueEntry(_ item: WorkItem, sources: InboxSources, unreadIds: String?) -> InboxEntry? {
        let hasUnreadAssignment = unreadIds != nil && item.attention?.reasons.contains(.newlyAssigned) == true
        if sources.newIssueIds.contains(item.id), !hasUnreadAssignment {
            return InboxEntry(
                id: "task:\(item.id)", reason: .newAssignment, date: item.updatedAt, revision: InboxRevision.assigned, content: .workItem(item))
        }
        guard let unreadIds, let attention = item.attention else { return nil }
        let date = max(item.updatedAt, attention.latestDate)
        if attention.reasons.contains(.newlyAssigned) {
            return InboxEntry(
                id: "task:\(item.id)", reason: .newAssignment, date: date, revision: "\(InboxRevision.assigned):\(unreadIds)",
                content: .workItem(item))
        }
        guard attention.reasons.contains(.newComment) else { return nil }
        return InboxEntry(id: "task:\(item.id)", reason: .newComment, date: date, revision: "comment:\(unreadIds)", content: .workItem(item))
    }

    private static func localTaskEntry(_ task: LocalTask) -> InboxEntry {
        InboxEntry(id: "local:\(task.id)", reason: .localTask, date: task.createdAt, revision: "created", content: .localTask(task))
    }

    private static func focusPendingEntry(_ entry: FocusPendingEntry) -> InboxEntry {
        InboxEntry(
            id: entry.id, reason: .focusPending, date: entry.incomingDate, revision: entry.incomingMessageTs, content: .focusPending(entry))
    }

    private static func slackEntry(_ item: SlackItem) -> InboxEntry {
        switch item {
        case .conversation(let conversation):
            return InboxEntry(
                id: "slack:\(item.id)", reason: .slackMessage, date: item.date,
                revision: "\(conversation.timestamp):\(conversation.unreadCount)", content: .slack(item))
        case .mention(let mention):
            return InboxEntry(id: "slack:\(item.id)", reason: .slackMention, date: item.date, revision: mention.timestamp, content: .slack(item))
        }
    }
}
