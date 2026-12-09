import BethCore
import SwiftUI

struct TaskAssistantView: View {
    let context: TaskAssistantContext?
    @Bindable var assistant: TaskAssistantModel
    let modelId: String?
    let useAsComment: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ask about this task or have a comment drafted. Claude cannot change anything.")
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(assistant.messages) { message in
                row(message)
            }
            if assistant.isAsking {
                ProgressView("Waiting for Claude").controlSize(.small)
            }
            if let error = assistant.errorMessage {
                Text(verbatim: ControlCharacterSanitizer.singleLine(error))
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            HStack {
                TextField("Your question", text: $assistant.question, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(prepare)
                Button("Ask…", action: prepare)
                    .disabled(!assistant.canAsk || context == nil)
                    .tooltip("Shows what is sent before anything leaves your Mac")
            }
        }
        .sheet(isPresented: Binding(get: { assistant.pendingPrompt != nil }, set: { if !$0 { assistant.discard() } })) {
            preview
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send this to Claude?").font(.headline)
            Text("It goes through your Claude Code login.").foregroundStyle(.secondary)
            ScrollView {
                Text(verbatim: assistant.pendingPrompt ?? "")
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 300)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { assistant.discard() }
                Button("Send") { Task { await assistant.send(modelId: modelId) } }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    private func row(_ message: TaskAssistantMessage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message.isFromUser ? "You" : "Claude")
                .font(.callout.weight(.semibold))
            Text(verbatim: ControlCharacterSanitizer.sanitized(message.text))
                .textSelection(.enabled)
            if !message.isFromUser {
                Button("Use as comment draft") { useAsComment(message.text) }
                    .tooltip("Copies the answer into the comment box. Nothing is posted.")
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(message.isFromUser ? 0.2 : 0.4), in: .rect(cornerRadius: 8))
    }

    private func prepare() {
        guard let context else { return }
        assistant.prepare(context)
    }
}
