import BethCore
import SwiftUI

struct FocusPendingDetailView: View {
    let entry: FocusPendingEntry
    let coordinator: FocusCoordinator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    SlackAvatarView(name: entry.senderDisplayName)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: ControlCharacterSanitizer.singleLine(entry.senderDisplayName))
                            .font(.title3.weight(.semibold))
                        Text("Waiting for your reply since \(entry.incomingDate.formatted(date: .omitted, time: .shortened))")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("Beth answered this direct message while Focus was on. It stays here until you reply in Slack.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Open in Slack") { coordinator.openInSlack(entry) }
                        .disabled(coordinator.store.link(for: entry) == nil)
                    Button("I'll get to it later") { coordinator.store.deferReminder() }
                        .tooltip("Stay quiet until you switch tasks again. This message stays in the Inbox.")
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Waiting for your reply")
    }
}
