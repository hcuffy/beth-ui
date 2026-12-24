import BethCore
import SwiftUI

struct VacationMenuBarToggle: View {
    let coordinator: VacationCoordinator

    var body: some View {
        let store = coordinator.store
        VStack(alignment: .leading, spacing: 4) {
            Toggle(
                isOn: Binding(get: { store.isEnabled }, set: { store.setEnabled($0) })
            ) {
                Label("Vacation Mode", systemImage: store.isEnabled ? "beach.umbrella.fill" : "beach.umbrella")
                    .foregroundStyle(store.isEnabled ? Color.orange : Color.primary)
            }
            .disabled(!store.isEnabled && !store.canEnable)
            .tooltip("Answers new direct messages and mentions in Slack for you while you are away.")
            Text(verbatim: ControlCharacterSanitizer.singleLine(store.status.line))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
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
    }
}
