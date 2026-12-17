import Foundation

@MainActor
public struct InboxReader {
    private let inbox: InboxStore
    private let tasks: TasksStore
    private let slack: SlackStore

    public init(inbox: InboxStore, tasks: TasksStore, slack: SlackStore) {
        self.inbox = inbox
        self.tasks = tasks
        self.slack = slack
    }

    public func select(id: String?, in entries: [InboxEntry]) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        inbox.markSeen(entry)
    }

    public func open(_ entry: InboxEntry) async {
        await markRead([entry])
    }

    public func markAllRead(_ entries: [InboxEntry]) async {
        await markRead(entries)
    }

    private func markRead(_ entries: [InboxEntry]) async {
        inbox.markSeen(entries)
        let workItems = entries.compactMap { entry -> WorkItem? in
            guard case .workItem(let item) = entry.content, item.kind == .notification || hasSourceReadState(item) else { return nil }
            return item
        }
        let slackItems = entries.compactMap { entry -> SlackItem? in
            guard case .slack(let item) = entry.content else { return nil }
            return item
        }
        if !workItems.isEmpty { _ = await tasks.markRead(workItems) }
        if !slackItems.isEmpty { _ = await slack.markRead(slackItems) }
    }

    private func hasSourceReadState(_ item: WorkItem) -> Bool {
        item.attention?.notificationIds.isEmpty == false
    }
}
