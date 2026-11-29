import BethCore
import SwiftUI

struct MenuBarTasksSection: View {
    let coordinator: TasksCoordinator

    private static let limit = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tasks")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            MenuBarTaskCounts(coordinator: coordinator)
            let items = TaskListGrouping.menuBarItems(
                coordinator.store.items, limit: Self.limit, isHighlighted: coordinator.store.needsAttention)
            if items.isEmpty {
                Text("No tasks yet. Connect GitHub, GitLab or Linear in Settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                Button {
                    coordinator.showInBeth(itemId: item.id)
                } label: {
                    HStack(spacing: 6) {
                        Text(verbatim: item.identifier)
                            .font(.callout.monospaced())
                            .foregroundStyle(.secondary)
                        Text(verbatim: ControlCharacterSanitizer.singleLine(item.title))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if coordinator.store.needsAttention(item), let attention = item.attention {
                            TaskAttentionBadge(attention: attention)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct MenuBarTaskCounts: View {
    let coordinator: TasksCoordinator

    var body: some View {
        let counts = TaskListCounts(coordinator.store.items)
        if !counts.isEmpty {
            HStack(spacing: 12) {
                count(counts.reviewRequests, "Reviews", scope: .all)
                count(counts.waitingForMerge, "Waiting for my merge", scope: .waitingForMerge)
                count(counts.assignedIssues, "Issues", scope: .all)
            }
            .font(.callout)
        }
    }

    private func count(_ value: Int, _ title: String, scope: TaskScope) -> some View {
        Button {
            coordinator.showInBeth(scope: scope)
        } label: {
            Text(verbatim: "\(title) \(value)")
                .lineLimit(1)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(value == 0 ? .secondary : .primary)
        .accessibilityLabel("\(value) \(title)")
    }
}
