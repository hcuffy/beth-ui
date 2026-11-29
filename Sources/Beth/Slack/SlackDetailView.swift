import BethCore
import SwiftUI

struct SlackDetailView: View {
    let item: SlackItem
    let coordinator: SlackCoordinator
    var marksSeenOnAppear = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                HStack {
                    Button("Open in Slack") { coordinator.openInSlack(item) }
                        .disabled(SlackLinkPolicy.openable(item.link) == nil)
                    Button("Copy link") { coordinator.copyLink(item) }
                        .disabled(SlackLinkPolicy.openable(item.link) == nil)
                }
                Divider()
                Text(verbatim: ControlCharacterSanitizer.sanitized(item.text))
                    .textSelection(.enabled)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(ControlCharacterSanitizer.singleLine(item.place))
        .task(id: item.id) { if marksSeenOnAppear { coordinator.markSeen(item) } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            SlackAvatarView(name: item.senderName)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: ControlCharacterSanitizer.singleLine(item.senderName))
                    .font(.title3.weight(.semibold))
                Text(verbatim: ControlCharacterSanitizer.singleLine(item.place))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(item.date, format: .dateTime)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
