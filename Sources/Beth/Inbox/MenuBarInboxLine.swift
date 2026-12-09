import BethCore
import SwiftUI

struct MenuBarInboxLine: View {
    let context: InboxContext
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        content
            .onChange(of: context.tasks.store.lastRefresh, initial: true) { context.observeIssues() }
    }

    @ViewBuilder
    private var content: some View {
        if let line = InboxSummary.line(context.countedEntries) {
            Button {
                context.openInboxSection { openWindow(id: "main") }
            } label: {
                Label {
                    Text(verbatim: line).lineLimit(2)
                } icon: {
                    Image(systemName: SidebarSection.inbox.symbolName)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the Inbox")
        }
    }
}
