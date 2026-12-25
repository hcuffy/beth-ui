import BethCore
import SwiftUI

struct AgentReplySheet: View {
    let reply: PendingAgentReply
    let coordinator: AgentCoordinator
    let sendRequest: Int
    let close: () -> Void
    @State private var failure: String?
    @State private var isSending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send this to the agent?")
                .font(.headline)
            Text("Beth types this text into the agent's terminal pane. The agent is a model, so the text is sent to it.")
                .font(.callout)
                .foregroundStyle(.secondary)
            LabeledContent("Agent") {
                Text(verbatim: reply.agentTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            LabeledContent("Where") {
                Text(verbatim: reply.detail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            LabeledContent("Text") {
                Text(verbatim: reply.message)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.callout)
            }
            HStack {
                Spacer()
                Button("Cancel", action: close)
                    .keyboardShortcut(.cancelAction)
                Button("Send", action: send)
                    .disabled(isSending)
            }
        }
        .padding(16)
        .frame(width: 460)
        .onChange(of: sendRequest) {
            if !isSending { send() }
        }
    }

    private func send() {
        isSending = true
        Task {
            let outcome = await coordinator.sendReply(reply)
            isSending = false
            if let message = outcome {
                failure = message
            } else {
                close()
            }
        }
    }
}
