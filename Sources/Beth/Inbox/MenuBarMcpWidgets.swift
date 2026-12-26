import BethCore
import SwiftUI

struct MenuBarMcpWidgets: View {
    let context: InboxContext
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let pinned = context.widgets.widgets(placedIn: .menuBar)
        if !pinned.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Pinned")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(pinned) { widget in
                    Button {
                        context.openInboxSection { openWindow(id: "main") }
                    } label: {
                        row(widget)
                    }
                    .buttonStyle(.plain)
                }
            }
            .onAppear { context.widgets.viewerAppeared(.menuBar) }
            .onDisappear { context.widgets.viewerDisappeared(.menuBar) }
        }
    }

    private func row(_ widget: McpWidget) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: ControlCharacterSanitizer.singleLine(widget.title)).lineLimit(1)
            Text(verbatim: firstLine(widget)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            if case .loaded(_, let date) = context.widgets.state(for: widget.id) {
                Text(date, style: .relative).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private func firstLine(_ widget: McpWidget) -> String {
        switch context.widgets.state(for: widget.id) {
        case .idle where !widget.isScheduledRunApproved: "Needs approval"
        case .loaded(let text, _): String(ControlCharacterSanitizer.singleLine(text.split(separator: "\n").first.map(String.init) ?? "").prefix(80))
        case .needsConfirmation: "Needs confirmation"
        case .failed: "Failed"
        case .serverMissing: "Server missing"
        default: "Loading"
        }
    }
}
