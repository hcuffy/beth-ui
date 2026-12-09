import BethCore
import SwiftUI

struct TaskRowView: View {
    let item: WorkItem
    var rules: [LabelRule] = []
    var isHighlighted = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    TaskSourceBadge(source: item.source)
                    Text(verbatim: item.identifier)
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if isHighlighted, let attention = item.attention {
                        TaskAttentionBadge(attention: attention)
                    }
                }
                Text(verbatim: ControlCharacterSanitizer.singleLine(item.title))
                    .font(.headline)
                    .lineLimit(2)
                Text(verbatim: detailLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                let chips = LabelChips.chips(for: item, rules: rules)
                if !chips.isEmpty {
                    LabelChipsView(chips: chips, limit: 4)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 4) {
                CheckStatusBadge(item: item)
                if item.updatedAt != .distantPast {
                    Text(item.updatedAt, format: .relative(presentation: .named))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .overlay(alignment: .leading) {
            if isHighlighted {
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: 3)
                    .offset(x: -8)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var detailLine: String {
        let parts = [item.projectPath ?? "", item.state]
        return ControlCharacterSanitizer.singleLine(parts.filter { !$0.isEmpty }.joined(separator: " · "))
    }
}
