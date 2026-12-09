import BethCore
import SwiftUI

struct TaskAttentionBadge: View {
    let attention: WorkItemAttention

    var body: some View {
        HStack(spacing: 4) {
            ForEach(attention.orderedReasons, id: \.self) { reason in
                Label(reason.badgeTitle, systemImage: reason.symbolName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .foregroundStyle(Color.accentColor)
                    .background(Color.accentColor.opacity(0.15), in: .capsule)
                    .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.6)))
                    .tooltip(TaskAttentionText.tooltip(for: reason, actor: attention.actorName))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(TaskAttentionText.accessibilityLabel(for: reason, actor: attention.actorName))
            }
        }
    }
}
