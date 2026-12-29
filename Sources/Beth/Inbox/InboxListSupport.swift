import BethCore
import SwiftUI

enum InboxShortcutKind {
    case standard
    case focusPending
}

struct InboxShortcutBar: View {
    let hasTimer: Bool
    let kind: InboxShortcutKind

    var body: some View {
        let hints = self.hints
        WrappingRow(spacing: 12) {
            ForEach(hints, id: \.self) { hint in
                Text(verbatim: hint).lineLimit(1)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Keyboard shortcuts: " + hints.joined(separator: ", "))
    }

    private var hints: [String] {
        switch kind {
        case .standard:
            ["↵ Row action", "⌘↵ Show", "E Done", "H Snooze", "S Start"] + (hasTimer ? ["T Timer"] : []) + ["/ Filter", "J/K Move"]
        case .focusPending:
            ["↵ Open in Slack", "⌘↵ Show", "E Dismiss", "/ Filter", "J/K Move"]
        }
    }
}

struct InboxSourceNotice: View {
    let line: String?
    let openSettings: () -> Void

    var body: some View {
        if let line {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(verbatim: line)
                Spacer(minLength: 4)
                Button("Check accounts", action: openSettings)
                    .buttonStyle(.link)
            }
            .font(.callout)
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
            .accessibilityElement(children: .combine)
        }
    }
}

struct InboxEmptyView: View {
    let status: InboxStatus
    let openSettings: () -> Void

    var body: some View {
        switch status {
        case .allClear:
            ContentUnavailableView(
                SidebarSection.inbox.emptyTitle, systemImage: SidebarSection.inbox.symbolName,
                description: Text(SidebarSection.inbox.emptyDescription))
        case .loading:
            ContentUnavailableView("Checking your sources", systemImage: "arrow.triangle.2.circlepath")
        case .nothingConnected:
            ContentUnavailableView {
                Label("Nothing connected yet", systemImage: SidebarSection.inbox.symbolName)
            } description: {
                Text("Add a GitHub, GitLab, Linear or Slack token, and what needs you will show up here.")
            } actions: {
                Button("Open Settings → Accounts", action: openSettings)
            }
        case .sourcesFailed:
            ContentUnavailableView {
                Label(status.failureLine ?? "A source failed to load", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Items from those sources may be missing. Check the account or its token.")
            } actions: {
                Button("Open Settings → Accounts", action: openSettings)
            }
        }
    }
}
