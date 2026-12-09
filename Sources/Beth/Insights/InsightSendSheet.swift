import BethCore
import SwiftUI

struct InsightSendSheet: View {
    let pending: PendingAsk
    let modelId: String?
    let send: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send this suggestion to Claude?")
                .font(.headline)
            Text("Beth opens a new terminal tab that runs Claude in plan mode with this prompt. The text is sent to the model.")
                .font(.callout)
                .foregroundStyle(.secondary)
            ScrollView {
                Text(verbatim: pending.prompt)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(minHeight: 160, maxHeight: 320)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
            LabeledContent("Folder") { Text(verbatim: pending.directory).textSelection(.enabled) }
            LabeledContent("Model") { Text(verbatim: ClaudeModel.launchLabel(for: modelId)) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Send", action: send)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 560)
    }
}
