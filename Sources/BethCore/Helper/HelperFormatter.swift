import Foundation

public enum HelperFormatter {
    public static let noTaskSource = "No task source connected."
    public static let separator = " · "

    public static func agents(_ snapshots: [SessionSnapshot]) -> [String] {
        let live = snapshots.filter(\.isLive)
        guard !live.isEmpty else { return ["No agents running."] }
        return live.map { snapshot in
            let parts = [snapshot.status.accessibilityLabel, snapshot.title, snapshot.projectName, snapshot.paneId.map { "pane \($0)" } ?? ""]
            return join(parts)
        }
    }

    public static func tasks(_ items: [WorkItem]) -> [String] {
        guard !items.isEmpty else { return ["No tasks."] }
        return items.map { join([$0.source.displayName, $0.identifier, $0.title, $0.state]) }
    }

    public static func taskResponse(_ items: [WorkItem], status: TaskListStatus) -> HelperResponse {
        let problems = status.problems
        if problems.isEmpty, status.hasRefreshed { return .success(tasks(items)) }
        let error = problems.isEmpty ? "Tasks have not loaded yet." : problems.joined(separator: " ")
        return HelperResponse(ok: false, lines: items.isEmpty ? nil : tasks(items), error: error)
    }

    public static func slack(conversations: [SlackUnreadConversation], mentions: [SlackMention], showsPreview: Bool) -> [String] {
        var lines = conversations.map { conversation -> String in
            let sender = conversation.senderName.isEmpty ? conversation.title : conversation.senderName
            let count = conversation.unreadCount == 1 ? "1 unread" : "\(conversation.unreadCount) unread"
            return join(["message", sender, conversation.title, count, preview(conversation.preview, showsPreview)])
        }
        lines += mentions.map { join(["mention", $0.senderName, $0.channelLabel, preview($0.text, showsPreview)]) }
        return lines.isEmpty ? ["No unread Slack messages."] : lines
    }

    private static func preview(_ text: String, _ isShown: Bool) -> String {
        isShown ? String(ControlCharacterSanitizer.singleLine(text).prefix(120)) : ""
    }

    private static func join(_ parts: [String]) -> String {
        parts.map(ControlCharacterSanitizer.singleLine).filter { !$0.isEmpty }.joined(separator: separator)
    }
}
