import BethCore
import SwiftUI

struct VacationMenuBarToggle: View {
    let coordinator: VacationCoordinator

    @State private var isConfirming = false

    var body: some View {
        let store = coordinator.store
        VStack(alignment: .leading, spacing: 4) {
            Toggle(
                isOn: Binding(
                    get: { store.isEnabled },
                    set: { isOn in
                        isConfirming = isOn
                        if !isOn { store.setEnabled(false) }
                    })
            ) {
                Label("Vacation Mode", systemImage: store.isEnabled ? "beach.umbrella.fill" : "beach.umbrella")
                    .foregroundStyle(store.isEnabled ? Color.orange : Color.primary)
            }
            .disabled(!store.isEnabled && (!store.canEnable || store.storageProblem != nil))
            .tooltip("Answers new direct messages and mentions in Slack for you while you are away.")
            if isConfirming, !store.isEnabled {
                AutoReplyConfirmation(question: "Turn on Vacation Mode? Beth sends this as you:", preview: store.replyPreview) {
                    isConfirming = false
                    store.setEnabled(true)
                } cancel: {
                    isConfirming = false
                }
            }
            Text(verbatim: ControlCharacterSanitizer.singleLine(store.status.line))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(store.storageProblem == nil ? 2 : nil)
            if let note = store.mentionsNote {
                Text(verbatim: note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            VacationProblemRetryButton(store: store)
        }
        .padding(.horizontal, store.isEnabled ? 8 : 0)
        .padding(.vertical, store.isEnabled ? 6 : 0)
        .background(store.isEnabled ? Color.orange.opacity(0.12) : Color.clear, in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .onDisappear { isConfirming = false }
    }
}
