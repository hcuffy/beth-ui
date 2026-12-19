import BethCore
import SwiftUI

struct InboxRowView: View {
    let entry: InboxEntry
    let isSeen: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(isSeen ? Color.clear : Color.accentColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)
                .accessibilityHidden(true)
            switch entry.content {
            case .agent(let snapshot): InboxAgentRow(snapshot: snapshot)
            case .workItem(let item): InboxWorkItemRow(item: item)
            case .slack(let item): InboxSlackRow(item: item)
            case .localTask(let task): InboxLocalTaskRow(task: task)
            case .focusPending(let pending): InboxFocusPendingRow(entry: pending)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                Text(entry.date, format: .relative(presentation: .named))
                    .font(.caption2)
                    .fontWeight(isSeen ? .regular : .bold)
                    .foregroundStyle(isSeen ? .secondary : .primary)
                Text(verbatim: "↵ \(primaryAction.title)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.quaternary.opacity(0.6), in: .capsule)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isSeen ? "Seen" : "Unseen")
        .accessibilityHint("Press Return to \(primaryAction.title)")
    }

    private var primaryAction: InboxPrimaryAction { InboxPrimaryAction(entry) }
}

private struct InboxAgentRow: View {
    let snapshot: SessionSnapshot

    var body: some View {
        AgentStatusIcon(status: snapshot.status)
            .frame(width: 18)
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: ControlCharacterSanitizer.singleLine(snapshot.title))
                .font(.headline)
                .lineLimit(1)
            Text(
                verbatim: ControlCharacterSanitizer.singleLine(
                    [snapshot.projectName, snapshot.branch].filter { !$0.isEmpty }.joined(separator: " · "))
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }
}

private struct InboxWorkItemRow: View {
    let item: WorkItem

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                TaskSourceBadge(source: item.source)
                Text(verbatim: item.identifier)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                CheckStatusBadge(item: item)
            }
            Text(verbatim: ControlCharacterSanitizer.singleLine(item.title))
                .font(.headline)
                .lineLimit(2)
            Text(verbatim: ControlCharacterSanitizer.singleLine(detailLine))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var detailLine: String {
        [item.projectPath ?? "", item.kind == .notification ? item.state : "", reviewText].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var reviewText: String {
        guard let review = item.review else { return "" }
        if review.decision == .changesRequested { return "Changes requested" }
        if review.approvals > 0 { return review.approvals == 1 ? "1 approval" : "\(review.approvals) approvals" }
        return review.decision == .reviewRequired ? "Review required" : ""
    }
}

private struct InboxSlackRow: View {
    let item: SlackItem

    var body: some View {
        SlackAvatarView(name: item.senderName.isEmpty ? item.place : item.senderName)
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: ControlCharacterSanitizer.singleLine("\(item.senderName) · \(item.place)"))
                .font(.headline)
                .lineLimit(1)
            Text(verbatim: ControlCharacterSanitizer.singleLine(item.text))
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }
}

private struct InboxLocalTaskRow: View {
    let task: LocalTask

    var body: some View {
        Image(systemName: "checklist")
            .frame(width: 18)
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: ControlCharacterSanitizer.singleLine(task.title))
                .font(.headline)
                .lineLimit(2)
            Text("From \(task.origin.title)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

private struct InboxFocusPendingRow: View {
    let entry: FocusPendingEntry

    var body: some View {
        SlackAvatarView(name: entry.senderDisplayName)
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: ControlCharacterSanitizer.singleLine(entry.senderDisplayName))
                .font(.headline)
                .lineLimit(1)
            Text("Waiting for your reply")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}
