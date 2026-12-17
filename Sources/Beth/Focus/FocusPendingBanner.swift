import BethCore
import SwiftUI

struct FocusPendingBanner: View {
    let coordinator: FocusCoordinator
    let appModel: AppModel

    var body: some View {
        let store = coordinator.store
        if store.showsReminder {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(verbatim: message(store))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) {
                        Button("I'll get to it later") { store.deferReminder() }
                            .buttonStyle(.bordered)
                            .tooltip("Stay quiet until you switch tasks again. The messages stay in the Inbox.")
                        Button("Show") { appModel.selection = .inbox }
                            .buttonStyle(.borderless)
                            .tooltip("Open the Inbox")
                    }
                    .controlSize(.small)
                    .fixedSize()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .accessibilityElement(children: .contain)
                Divider()
            }
        }
    }

    private func message(_ store: FocusStore) -> String {
        let names = store.pendingEntries.map { ControlCharacterSanitizer.singleLine($0.senderDisplayName) }
        return "Waiting for your reply: " + names.joined(separator: ", ")
    }
}
