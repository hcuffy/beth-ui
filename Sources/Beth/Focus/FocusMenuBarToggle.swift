import BethCore
import SwiftUI

struct FocusMenuBarToggle: View {
    let coordinator: FocusCoordinator

    var body: some View {
        let store = coordinator.store
        VStack(alignment: .leading, spacing: 4) {
            Toggle(
                "Focus auto-reply",
                isOn: Binding(get: { store.isEnabled }, set: { store.setEnabled($0) })
            )
            .tooltip("Answers new direct messages in Slack for you while Focus is on.")
            Text(verbatim: statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            if store.status == .problem(.needsSendScope) {
                Button("Check again") { store.retry() }
                    .controlSize(.small)
                    .tooltip("Tries again after you add the Slack scope.")
            }
        }
    }

    private var statusText: String {
        let store = coordinator.store
        let line = ControlCharacterSanitizer.singleLine(store.status.line)
        guard store.isEnabled, !store.pendingEntries.isEmpty else { return line }
        return "\(line) · \(store.pendingEntries.count) waiting for your reply"
    }
}
