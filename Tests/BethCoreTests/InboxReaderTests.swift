import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class NotificationClient: TaskNotificationClient, Sendable {
    let source: TaskSource
    private let items: Mutex<[WorkItem]>
    private let failure: Mutex<TaskClientError?>
    private let attempts = Mutex<[String]>([])
    private let fetches = Mutex(0)

    init(source: TaskSource = .github, items: [WorkItem], failure: TaskClientError? = nil) {
        self.source = source
        self.items = Mutex(items)
        self.failure = Mutex(failure)
    }

    var attemptedIdentifiers: [String] { attempts.withLock { $0 } }
    var fetchCount: Int { fetches.withLock { $0 } }

    func currentAccount() async throws(TaskClientError) -> TaskAccount { TaskAccount(login: "test-user", displayName: "Test User") }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        fetches.withLock { $0 += 1 }
        return items.withLock { $0 }
    }

    func markNotificationsRead(for item: WorkItem) async throws(TaskClientError) {
        attempts.withLock { $0.append(item.identifier) }
        if let error = failure.withLock({ $0 }) { throw error }
        items.withLock { list in list.removeAll { $0.identifier == item.identifier } }
    }
}

@MainActor
struct InboxReaderTests {
    private let now = InboxFixtures.base
    private let slack = SlackStore(dependencies: SlackStoreDependencies(makeClient: { nil }))

    private func notification(_ number: Int) -> WorkItem {
        var item = InboxFixtures.workItem(kind: .notification, number: number)
        item.attention = WorkItemAttention(reasons: [.newComment], latestDate: now, notificationIds: ["github-thread:\(number)"])
        return item
    }

    private func makeTasks(_ client: NotificationClient) -> TasksStore {
        TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == client.source ? client : nil }, now: { now }))
    }

    private func entries(_ tasks: TasksStore, _ inbox: InboxStore) -> [InboxEntry] {
        let unread = Set(tasks.items.filter(tasks.needsAttention).map(\.id))
        return inbox.visible(InboxBuilder.entries(InboxSources(agents: [], workItems: tasks.items, slackItems: [], unreadAttentionIds: unread)))
    }

    private func linearIssue(_ number: Int) -> WorkItem {
        var item = InboxFixtures.workItem(source: .linear, kind: .issue, number: number)
        var attention = WorkItemAttention(reasons: [.newComment], latestDate: now, notificationIds: ["n\(number)"])
        attention.commentNotificationIds = ["n\(number)"]
        item.attention = attention
        return item
    }

    @Test func openingANotificationMarksItSeenAndReadOnGitHub() async {
        let client = NotificationClient(items: [notification(1), notification(2)])
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let opened = entries(tasks, inbox)[0]
        await InboxReader(inbox: inbox, tasks: tasks, slack: slack).open(opened)
        #expect(client.attemptedIdentifiers.count == 1)
        #expect(inbox.isSeen(opened))
        #expect(entries(tasks, inbox).count == 1)
        #expect(inbox.unseen(entries(tasks, inbox)).count == 1)
    }

    @Test func openingStillLowersTheCountWhenGitHubRefuses() async {
        let client = NotificationClient(items: [notification(1), notification(2)], failure: .forbidden)
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let opened = entries(tasks, inbox)[0]
        await InboxReader(inbox: inbox, tasks: tasks, slack: slack).open(opened)
        #expect(client.attemptedIdentifiers.count == 1)
        #expect(inbox.isSeen(opened))
        #expect(entries(tasks, inbox).count == 2)
        #expect(inbox.unseen(entries(tasks, inbox)).count == 1)
    }

    @Test func aRefusedThreadComesBackUnseenAfterNewActivity() async {
        let client = NotificationClient(items: [notification(1)], failure: .forbidden)
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        await InboxReader(inbox: inbox, tasks: tasks, slack: slack).open(entries(tasks, inbox)[0])
        var newer = notification(1)
        newer.updatedAt = now.addingTimeInterval(600)
        let changed = InboxBuilder.entries(InboxSources(agents: [], workItems: [newer], slackItems: []))
        #expect(inbox.unseen(changed).count == 1)
    }

    @Test func openingAnEntryThatIsNotANotificationNeverCallsGitHub() async {
        let review = InboxFixtures.workItem(kind: .reviewRequest, number: 9)
        let client = NotificationClient(items: [review])
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let opened = entries(tasks, inbox)[0]
        await InboxReader(inbox: inbox, tasks: tasks, slack: slack).open(opened)
        #expect(client.attemptedIdentifiers.isEmpty)
        #expect(inbox.isSeen(opened))
    }

    @Test func selectingMarksSeenWithoutTouchingGitHub() async {
        let client = NotificationClient(items: [notification(1)])
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let selected = entries(tasks, inbox)[0]
        InboxReader(inbox: inbox, tasks: tasks, slack: slack).select(id: selected.id, in: [selected])
        #expect(inbox.isSeen(selected))
        #expect(client.attemptedIdentifiers.isEmpty)
    }

    @Test func markAllReadClearsTheCountAndRefreshesOnce() async {
        let client = NotificationClient(items: (1...4).map(notification))
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let before = client.fetchCount
        await InboxReader(inbox: inbox, tasks: tasks, slack: slack).markAllRead(entries(tasks, inbox))
        #expect(client.attemptedIdentifiers.count == 4)
        #expect(client.fetchCount == before + 1)
        #expect(inbox.unseen(entries(tasks, inbox)).isEmpty)
    }

    @Test func markAllReadStopsCallingGitHubAfterARefusalButStillClearsTheCount() async {
        let client = NotificationClient(items: (1...4).map(notification), failure: .forbidden)
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let all = entries(tasks, inbox)
        await InboxReader(inbox: inbox, tasks: tasks, slack: slack).markAllRead(all)
        #expect(client.attemptedIdentifiers.count == 1)
        #expect(inbox.unseen(all).isEmpty)
    }

    @Test func openingALinearIssueWithUnreadNotificationsMarksItReadInLinear() async {
        let client = NotificationClient(source: .linear, items: [linearIssue(1), linearIssue(2)])
        let tasks = makeTasks(client)
        let inbox = InboxStore(now: { now })
        await tasks.refresh()
        let opened = entries(tasks, inbox)[0]
        await InboxReader(inbox: inbox, tasks: tasks, slack: slack).open(opened)
        #expect(client.attemptedIdentifiers.count == 1)
        #expect(inbox.unseen(entries(tasks, inbox)).count == 1)
    }

    @Test func openingASlackEntryMarksTheConversationReadInSlack() async throws {
        let account = SlackAccount(userId: "U000ME", teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/")
        let link = try #require(SlackLinkPolicy.channelLink(teamId: "T000", channelId: "D000A"))
        var conversation = SlackUnreadConversation(channelId: "D000A", kind: .directMessage, title: "Ann Example", link: link)
        conversation.unreadCount = 2
        conversation.timestamp = "1700000400.000100"
        let slackClient = MarkingSlackClient(snapshot: SlackSnapshot(account: account, conversations: [conversation], mentions: []))
        let slackStore = SlackStore(dependencies: SlackStoreDependencies(makeClient: { slackClient }, now: { now }))
        await slackStore.refresh()
        let inbox = InboxStore(now: { now })
        let tasks = makeTasks(NotificationClient(items: []))
        let sources = InboxSources(agents: [], workItems: [], slackItems: slackStore.latestItems)
        let opened = try #require(InboxBuilder.entries(sources).first)
        await InboxReader(inbox: inbox, tasks: tasks, slack: slackStore).open(opened)
        #expect(slackClient.recordedMarks == ["D000A@1700000400.000100"])
        #expect(inbox.isSeen(opened))
    }

    @Test func aSlackRefusalStillMarksTheEntrySeenHere() async throws {
        let account = SlackAccount(userId: "U000ME", teamId: "T000", teamName: "Example Team", url: "https://example.slack.com/")
        let link = try #require(SlackLinkPolicy.channelLink(teamId: "T000", channelId: "C000"))
        let mention = SlackMention(channelId: "C000", timestamp: "1700000500.000200", link: link)
        let denied = SlackError.missingScope(needed: "channels:write")
        let slackClient = MarkingSlackClient(
            snapshot: SlackSnapshot(account: account, conversations: [], mentions: [mention]), failures: ["C": denied])
        let slackStore = SlackStore(
            dependencies: SlackStoreDependencies(makeClient: { slackClient }, now: { Date(timeIntervalSince1970: 1_700_001_000) }))
        await slackStore.refresh()
        let inbox = InboxStore(now: { now })
        let opened = try #require(InboxBuilder.entries(InboxSources(agents: [], workItems: [], slackItems: slackStore.latestItems)).first)
        await InboxReader(inbox: inbox, tasks: makeTasks(NotificationClient(items: [])), slack: slackStore).open(opened)
        #expect(inbox.isSeen(opened))
        #expect(slackStore.unreadMentions.isEmpty)
        #expect(slackStore.readMarkNotice?.contains("channels:write") == true)
    }

    @Test func newActivityOnTheSelectedEntryStaysUnseenUntilTheSelectionChanges() async {
        let inbox = InboxStore(now: { now })
        let tasks = makeTasks(NotificationClient(items: []))
        let reader = InboxReader(inbox: inbox, tasks: tasks, slack: slack)
        let first = InboxFixtures.entry(id: "task:a", revision: "r1")
        reader.select(id: first.id, in: [first])
        #expect(inbox.isSeen(first))
        let changed = InboxFixtures.entry(id: "task:a", revision: "r2")
        #expect(inbox.unseen([changed]).count == 1)
        let other = InboxFixtures.entry(id: "task:b", revision: "r1")
        reader.select(id: other.id, in: [changed, other])
        #expect(inbox.unseen([changed]).count == 1)
        #expect(inbox.isSeen(other))
    }

    @Test func selectingNothingOrAnUnknownEntryMarksNothing() async {
        let inbox = InboxStore(now: { now })
        let reader = InboxReader(inbox: inbox, tasks: makeTasks(NotificationClient(items: [])), slack: slack)
        let entry = InboxFixtures.entry()
        reader.select(id: nil, in: [entry])
        reader.select(id: "task:missing", in: [entry])
        #expect(inbox.unseen([entry]).count == 1)
    }
}
