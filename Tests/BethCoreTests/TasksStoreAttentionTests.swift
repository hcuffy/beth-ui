import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class AttentionClient: TaskNotificationClient, Sendable {
    let source = TaskSource.linear
    private let items: Mutex<[WorkItem]>
    private let marked = Mutex<[String]>([])

    init(items: [WorkItem]) {
        self.items = Mutex(items)
    }

    var markedIdentifiers: [String] { marked.withLock { $0 } }

    func set(_ newItems: [WorkItem]) {
        items.withLock { $0 = newItems }
    }

    func currentAccount() async throws(TaskClientError) -> TaskAccount { TaskAccount(login: "test-user", displayName: "Test User") }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] { items.withLock { $0 } }

    func markNotificationsRead(for item: WorkItem) async throws(TaskClientError) {
        marked.withLock { $0.append(item.identifier) }
        items.withLock { list in list = list.map { $0.identifier == item.identifier ? withoutAttention($0) : $0 } }
    }

    private func withoutAttention(_ item: WorkItem) -> WorkItem {
        var copy = item
        copy.attention = nil
        return copy
    }
}

@MainActor
struct TasksStoreAttentionTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func item(_ identifier: String, ids: [String] = [], updated: TimeInterval = 0, comments: [String] = []) -> WorkItem {
        var value = WorkItem(
            source: .linear, kind: .issue, identifier: identifier, title: "Title",
            url: URL(string: "https://example.com/\(identifier)") ?? URL(fileURLWithPath: "/"))
        value.updatedAt = Date(timeIntervalSince1970: updated)
        if !ids.isEmpty {
            var attention = WorkItemAttention(reasons: [.newlyAssigned], latestDate: now, notificationIds: ids)
            attention.commentNotificationIds = comments
            if !comments.isEmpty { attention.reasons.insert(.newComment) }
            value.attention = attention
        }
        return value
    }

    private func store(_ client: AttentionClient, seen: TaskSeenStorage? = nil) -> TasksStore {
        TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .linear ? client : nil }, now: { now }), seenStorage: seen)
    }

    @Test func unseenAttentionCountsAndSortsFirstUntilSeen() async {
        let client = AttentionClient(items: [item("ABC-1", updated: 9), item("ABC-2", ids: ["n1"], updated: 1)])
        let store = store(client)
        await store.refresh()
        #expect(store.attentionCount == 1)
        #expect(store.orderedItems.map(\.identifier) == ["ABC-2", "ABC-1"])
        #expect(store.filtered(matching: "").map(\.identifier) == ["ABC-2", "ABC-1"])
        store.markSeen(store.items[1])
        #expect(store.attentionCount == 0)
        #expect(store.orderedItems.map(\.identifier) == ["ABC-1", "ABC-2"])
    }

    @Test func attentionWithoutReasonsIsNotHighlighted() async {
        var value = item("ABC-3")
        value.attention = WorkItemAttention(reasons: [], latestDate: now, notificationIds: ["n9"])
        let store = store(AttentionClient(items: [value]))
        await store.refresh()
        #expect(store.needsAttention(value) == false)
        #expect(store.attentionCount == 0)
    }

    @Test func aNewNotificationIdOnASeenItemHighlightsAgain() async {
        let client = AttentionClient(items: [item("ABC-1", ids: ["n1"])])
        let store = store(client)
        await store.refresh()
        store.markSeen(store.items[0])
        client.set([item("ABC-1", ids: ["n2", "n1"], comments: ["n2"])])
        await store.refresh()
        #expect(store.needsAttention(store.items[0]))
    }

    @Test func seenSurvivesARestartThroughTheFile() async throws {
        let directory = NSTemporaryDirectory() + "beth-store-seen-" + UUID().uuidString
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let storage = TaskSeenStorage(paths: BethSupportPaths(directory: directory))
        let client = AttentionClient(items: [item("ABC-1", ids: ["n1"])])
        let first = store(client, seen: storage)
        await first.refresh()
        first.markSeen(first.items[0])
        let second = store(client, seen: storage)
        await second.refresh()
        #expect(second.attentionCount == 0)
    }

    @Test func markReadCallsTheClientMarksSeenAndRefreshes() async {
        let client = AttentionClient(items: [item("ABC-1", ids: ["n1"])])
        let store = store(client)
        await store.refresh()
        let failure = await store.markRead(store.items[0])
        #expect(failure == nil)
        #expect(client.markedIdentifiers == ["ABC-1"])
        #expect(store.items[0].attention == nil)
        #expect(store.attentionCount == 0)
    }

    @Test func newCommentCallbackFiresOnlyForUnseenCommentsAfterTheFirstLoad() async {
        let client = AttentionClient(items: [item("ABC-1", ids: ["n1", "c1"], comments: ["c1"])])
        let store = store(client)
        let received = Mutex<[String]>([])
        store.onNewComments = { items in received.withLock { $0 += items.map(\.identifier) } }
        await store.refresh()
        #expect(received.withLock { $0 }.isEmpty)
        client.set([item("ABC-1", ids: ["c2", "n1", "c1"], comments: ["c2", "c1"]), item("ABC-2", ids: ["c3"], comments: ["c3"])])
        await store.refresh()
        #expect(received.withLock { $0 } == ["ABC-1"])
    }

    @Test func commentNotificationTextIsSanitizedAndHasNoCommentBody() {
        var value = item("ABC-1", ids: ["c1"], comments: ["c1"])
        value.attention?.actorName = WorkItemAttention.sanitizedActor("Example\nActor")
        #expect(TaskAttentionText.newCommentBody(for: value) == "ABC-1: new comment from Example Actor")
        value.attention?.actorName = nil
        #expect(TaskAttentionText.newCommentBody(for: value) == "ABC-1: new comment")
    }

    @Test func highlightedItemsSortFirstInsideGroupsAndInTheMenuBar() {
        var review = item("R-1")
        review.kind = .reviewRequest
        let plain = item("ABC-1")
        let hot = item("ABC-2", ids: ["n1"])
        let items = [review, plain, hot]
        let isHot: (WorkItem) -> Bool = { $0.attention != nil }
        let ordered = TaskListGrouping.highlightedFirst(items, isHighlighted: isHot)
        #expect(TaskListGrouping.groups(ordered).map { $0.items.map(\.identifier) } == [["R-1"], ["ABC-2", "ABC-1"]])
        #expect(TaskListGrouping.menuBarItems(items, limit: 5, isHighlighted: isHot).map(\.identifier) == ["ABC-2", "R-1", "ABC-1"])
        #expect(TaskListGrouping.menuBarItems(items, limit: 5).map(\.identifier) == ["R-1", "ABC-1", "ABC-2"])
    }

    @Test func workItemWithAttentionStaysCodable() throws {
        let value = item("ABC-1", ids: ["n1"])
        let decoded = try JSONDecoder().decode(WorkItem.self, from: try JSONEncoder().encode(value))
        #expect(decoded == value)
    }
}
