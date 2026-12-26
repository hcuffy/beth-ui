import AppKit
import BethCore
import SwiftUI

struct McpWidgetCardView: View {
    let widget: McpWidget
    let widgets: McpWidgetsStore
    let onEdit: () -> Void
    let onConfirmConnection: () -> Void
    @State private var isExpanded = false
    @State private var isConfirmingUnpin = false
    @State private var reviewed: McpWidget?
    @State private var approvalError: String?

    private var state: McpWidgetState { widgets.state(for: widget.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: ControlCharacterSanitizer.singleLine(widget.title))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                if case .loaded(_, let date) = state {
                    Text(date, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            content
            if !widget.isScheduledRunApproved { approvalNotice }
            HStack(spacing: 6) {
                Button("Refresh") { Task { await widgets.refresh(id: widget.id) } }
                Button("Copy", action: copy).disabled(widgets.fullText(for: widget.id) == nil)
                Button("Edit", action: onEdit)
                Button("Unpin") { isConfirmingUnpin = true }
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 8))
        .confirmationDialog("Unpin this widget?", isPresented: $isConfirmingUnpin) {
            Button("Unpin", role: .destructive) { try? widgets.unpin(id: widget.id) }
        }
        .confirmationDialog("Allow automatic refresh?", isPresented: isReviewing, presenting: reviewed) { candidate in
            Button("Allow") { approve(candidate) }
        } message: { candidate in
            Text(verbatim: approvalSummary(candidate))
        }
    }

    private var approvalNotice: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                statusText("Automatic refresh is off until you approve it.", color: .orange)
                Button("Approve…") { reviewed = widget }.controlSize(.small)
            }
            if let approvalError { statusText(approvalError, color: .red) }
        }
    }

    private var isReviewing: Binding<Bool> {
        Binding(get: { reviewed != nil }, set: { isShown in if !isShown { reviewed = nil } })
    }

    private func approvalSummary(_ candidate: McpWidget) -> String {
        let arguments = String(ControlCharacterSanitizer.sanitized(JsonValue.object(candidate.arguments).renderedText).prefix(500))
        let tool = ControlCharacterSanitizer.singleLine(candidate.toolName)
        return "Beth will run \(tool) every \(candidate.refreshMinutes) min with these arguments:\n\(arguments)"
    }

    private func approve(_ candidate: McpWidget) {
        do {
            try widgets.approveScheduledRefresh(of: candidate)
            approvalError = nil
        } catch {
            approvalError = error.message
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .idle: statusText("Not loaded yet.")
        case .loading: ProgressView().controlSize(.small)
        case .loaded(let text, _): preview(text)
        case .failed(let message): statusText(String(ControlCharacterSanitizer.singleLine(message).prefix(200)), color: .red)
        case .needsConfirmation:
            HStack {
                statusText("Needs confirmation to run the server command.", color: .orange)
                Button("Confirm…", action: onConfirmConnection).controlSize(.small)
            }
        case .serverMissing: statusText("The server was removed or disabled.", color: .orange)
        }
    }

    private func preview(_ text: String) -> some View {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let isLong = lines.count > 6
        let shown = isExpanded || !isLong ? text : lines.prefix(6).joined(separator: "\n")
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: shown.isEmpty ? "(no output)" : shown)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            if isLong {
                Button(isExpanded ? "Show less" : "Show more") { isExpanded.toggle() }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
    }

    private func statusText(_ text: String, color: Color = .secondary) -> some View {
        Text(verbatim: text).font(.callout).foregroundStyle(color)
    }

    private func copy() {
        guard let text = widgets.fullText(for: widget.id) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
