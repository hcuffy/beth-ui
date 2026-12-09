import BethCore
import SwiftUI

struct PaletteAskConfirmView: View {
    let pending: PendingAsk
    let modelId: String?
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send this to Claude?")
                .font(.headline)
            Text("Beth opens a new terminal tab that runs Claude with this prompt. The text is sent to the model.")
                .font(.callout)
                .foregroundStyle(.secondary)
            LabeledContent("Prompt") {
                Text(verbatim: pending.prompt)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            LabeledContent("Folder") {
                Text(verbatim: pending.directory)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            LabeledContent("Model") {
                Text(verbatim: ClaudeModel.launchLabel(for: modelId))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Run Claude", action: confirm)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }
}
