import BethCore
import SwiftUI

struct MenuBarSlackSection: View {
    let coordinator: SlackCoordinator
    @Environment(FeatureSupervisor.self) private var supervisor

    private static let limit = 3

    var body: some View {
        let store = coordinator.store
        let faultReport = supervisor.health(of: .slack).faultReport
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Slack")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                if store.totalUnread > 0, faultReport == nil {
                    Text(verbatim: String(store.totalUnread))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("\(store.totalUnread) unread")
                }
            }
            if let faultReport {
                MenuBarFaultRow(report: faultReport, actions: coordinator.faultActions)
            } else {
                unreadItems(store)
            }
        }
    }

    @ViewBuilder
    private func unreadItems(_ store: SlackStore) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            let items = Array(store.latestItems.prefix(Self.limit))
            if items.isEmpty {
                Text(emptyText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                Button {
                    coordinator.openInSlack(item)
                } label: {
                    Text(verbatim: line(for: item))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var emptyText: String {
        coordinator.store.state == .notConfigured ? "Slack is not set up. Connect it in Settings." : "No unread messages."
    }

    private func line(for item: SlackItem) -> String {
        ControlCharacterSanitizer.singleLine("\(item.senderName) · \(item.place): \(item.text)")
    }
}
