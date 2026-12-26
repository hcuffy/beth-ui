import BethCore
import SwiftUI

struct McpWidgetApprovalSheet: View {
    let widgets: McpWidgetsStore
    let candidate: McpWidget
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Allow automatic refresh?")
                .font(.headline)
            Text(verbatim: summary)
                .textSelection(.enabled)
            Text("Arguments")
                .font(.subheadline.weight(.medium))
            ScrollView {
                Text(verbatim: ControlCharacterSanitizer.sanitized(JsonValue.object(candidate.arguments).renderedText))
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(minHeight: 60, maxHeight: 240)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
            if let errorMessage {
                Text(verbatim: errorMessage).font(.callout).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Allow", action: approve)
            }
        }
        .padding(16)
        .frame(width: 420)
    }

    private var summary: String {
        let server = ControlCharacterSanitizer.singleLine(widgets.serverName(of: candidate) ?? "Unknown server")
        let tool = ControlCharacterSanitizer.singleLine(candidate.toolName)
        return "Server: \(server)\nTool: \(tool)\nEvery \(candidate.refreshMinutes) min"
    }

    private func approve() {
        do {
            try widgets.approveScheduledRefresh(of: candidate)
            dismiss()
        } catch {
            errorMessage = error.message
        }
    }
}
