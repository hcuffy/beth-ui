import BethCore
import Foundation

enum InboxFixtures {
    static let base = Date(timeIntervalSince1970: 1_800_000_000)

    static func agent(id: String = SessionFixtures.firstId, status: AgentStatus, modified: Date = base) -> SessionSnapshot {
        SessionSnapshot(session: SessionFixtures.session(id: id, modified: modified), status: status, isLive: true, paneId: nil)
    }

    static func workItem(
        source: TaskSource = .github, kind: WorkItemKind, number: Int = 1, updated: Date = base, check: CheckStatus? = nil, draft: Bool = false
    ) -> WorkItem {
        let marker = kind == .issue ? "#" : "!"
        var item = WorkItem(
            source: source, kind: kind, identifier: "\(marker)\(number)", title: "Title \(number)",
            url: URL(string: "https://example.com/example/app/\(number)") ?? URL(fileURLWithPath: "/"))
        item.projectPath = "example/app"
        item.updatedAt = updated
        item.checkStatus = check
        item.isDraft = draft
        return item
    }

    static func conversation(channel: String = "D000A", timestamp: String = "1700000000.000100", unread: Int = 1) -> SlackItem {
        var value = SlackUnreadConversation(
            channelId: channel, kind: .directMessage, title: "Ann Example",
            link: URL(string: "https://example.slack.com/archives/\(channel)") ?? URL(fileURLWithPath: "/"))
        value.unreadCount = unread
        value.timestamp = timestamp
        return .conversation(value)
    }

    static func mention(timestamp: String = "1700000500.000100") -> SlackItem {
        var value = SlackMention(
            channelId: "C000A", timestamp: timestamp, link: URL(string: "https://example.slack.com/archives/C000A") ?? URL(fileURLWithPath: "/"))
        value.text = "ping"
        return .mention(value)
    }

    static func entry(id: String = "task:x", revision: String = "r1") -> InboxEntry {
        InboxEntry(id: id, reason: .reviewRequested, date: base, revision: revision, content: .workItem(workItem(kind: .reviewRequest)))
    }
}
