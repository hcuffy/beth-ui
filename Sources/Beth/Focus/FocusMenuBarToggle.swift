import BethCore
import SwiftUI

struct FocusMenuBarToggle: View {
    let coordinator: FocusCoordinator

    @State private var isConfirming = false

    var body: some View {
        let store = coordinator.store
        VStack(alignment: .leading, spacing: 4) {
            Toggle(
                "Focus auto-reply",
                isOn: Binding(
                    get: { store.isEnabled },
                    set: { isOn in
                        isConfirming = isOn
                        if !isOn { store.setEnabled(false) }
                    })
            )
            .disabled(!store.isEnabled && store.storageProblem != nil)
            .tooltip("Answers new direct messages in Slack for you while Focus is on.")
            if isConfirming, !store.isEnabled {
                AutoReplyConfirmation(question: "Turn on Focus auto-reply? Beth sends this as you:", preview: store.replyPreview.text) {
                    isConfirming = false
                    store.setEnabled(true)
                } cancel: {
                    isConfirming = false
                }
            }
            Text(verbatim: statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(store.storageProblem == nil ? 2 : nil)
            FocusProblemRetryButton(store: store)
        }
        .onDisappear { isConfirming = false }
    }

    private var statusText: String {
        let store = coordinator.store
        let line = ControlCharacterSanitizer.singleLine(store.status.line)
        guard store.isEnabled, !store.pendingEntries.isEmpty else { return line }
        return "\(line) · \(store.pendingEntries.count) waiting for your reply"
    }
}
