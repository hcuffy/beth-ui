import BethCore
import SwiftUI

struct McpPendingRun: Identifiable {
    let id = UUID()
    let serverName: String
    let toolName: String
    let arguments: [String: JsonValue]
    let risk: McpToolRisk
    let secretFields: [String]
}

struct McpRunConfirmSheet: View {
    let pending: McpPendingRun
    let onRun: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.weight(.semibold))
            McpRiskBadge(risk: pending.risk)
            Text("Server: \(serverText)")
            Text("Tool: \(toolText)")
            if !pending.secretFields.isEmpty {
                Label(secretWarning, systemImage: "key.fill")
                    .foregroundStyle(.orange)
            }
            Text("Arguments")
                .font(.subheadline.weight(.medium))
            ScrollView {
                Text(verbatim: ControlCharacterSanitizer.sanitized(JsonValue.object(pending.arguments).renderedText))
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(minHeight: 80, maxHeight: 240)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Run", role: pending.risk == .destructive ? .destructive : nil, action: onRun)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private var serverText: String { ControlCharacterSanitizer.singleLine(pending.serverName) }
    private var toolText: String { ControlCharacterSanitizer.singleLine(pending.toolName) }

    private var title: String {
        pending.risk == .destructive ? "Run a destructive tool?" : "Run this tool?"
    }

    private var secretWarning: String {
        "Looks like a secret: \(pending.secretFields.joined(separator: ", ")). It will be sent to \(serverText)."
    }
}
