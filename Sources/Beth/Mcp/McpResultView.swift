import AppKit
import BethCore
import SwiftUI

struct McpResultContext {
    let services: McpRunnerServices
    let serverName: String
    let toolName: String
}

struct McpResultView: View {
    let outcome: McpRunOutcome
    let context: McpResultContext
    @State private var pendingSend: PendingAsk?
    @State private var containsSecret = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch outcome {
        case .finished(let result): finished(result)
        case .failed(let message): failure(message)
        case .busy, .cancelled: EmptyView()
        }
    }

    private func finished(_ result: McpToolResult) -> some View {
        let display = McpResultDisplay(result: result)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(
                    result.isError ? "The tool reported an error" : "Result",
                    systemImage: result.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                )
                .font(.subheadline.weight(.medium))
                .foregroundStyle(result.isError ? .red : .green)
                Spacer()
                Button("Copy") { copy(display.text) }
                    .controlSize(.small)
                Button("Send to Claude in terminal") { beginSend(display.text) }
                    .controlSize(.small)
                    .disabled(containsSecret)
                    .tooltip(
                        containsSecret
                            ? "The result contains a value that looks like a secret, so it is not sent to a model."
                            : "Open a new terminal tab with this result in Claude.")
            }
            Text(verbatim: display.text.isEmpty ? "(no output)" : display.text)
                .font(.callout.monospaced())
                .foregroundStyle(result.isError ? .red : .primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
            if display.isTruncated {
                Text("Truncated to the first 200,000 characters.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: display.text) { containsSecret = McpResultPrompt.containsSecret(result: display.text) }
        .sheet(item: $pendingSend) { pending in
            McpSendToClaudeSheet(
                pending: pending, modelId: context.services.modelId,
                send: {
                    pendingSend = nil
                    context.services.sendToClaude(pending)
                    dismiss()
                },
                cancel: { pendingSend = nil })
        }
    }

    private func beginSend(_ text: String) {
        let prompt = McpResultPrompt.text(server: context.serverName, tool: context.toolName, result: text)
        pendingSend = PendingAsk(prompt: prompt, directory: context.services.askDirectory)
    }

    private func failure(_ message: String) -> some View {
        Label {
            Text(verbatim: ControlCharacterSanitizer.sanitized(message))
                .textSelection(.enabled)
        } icon: {
            Image(systemName: "xmark.octagon.fill")
        }
        .font(.callout)
        .foregroundStyle(.red)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

extension PendingAsk: Identifiable {
    var id: String { directory + "\n" + prompt }
}
