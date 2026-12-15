import Foundation

@MainActor
public struct InboxReader {
    private let inbox: InboxStore
    private let tasks: TasksStore

    public init(inbox: InboxStore, tasks: TasksStore) {
        self.inbox = inbox
        self.tasks = tasks
    }

    public func select(_ entry: InboxEntry) {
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
        let notifications = entries.compactMap { entry -> WorkItem? in
            guard case .workItem(let item) = entry.content, item.kind == .notification else { return nil }
            return item
        }
        guard !notifications.isEmpty else { return }
        _ = await tasks.markRead(notifications)
    }
}
