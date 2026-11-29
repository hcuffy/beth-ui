import BethCore
import SwiftUI

struct PaletteRowView: View {
    let item: PaletteItem
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbolName)
                .frame(width: 18)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .accessibilityHidden(true)
            Text(verbatim: item.title)
                .lineLimit(1)
            if let subtitle = item.subtitle, !subtitle.isEmpty {
                Text(verbatim: subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let shortcut = item.shortcut {
                Text(verbatim: shortcut)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isSelected ? Color.accentColor.opacity(0.18) : .clear, in: .rect(cornerRadius: 6))
        .contentShape(.rect)
    }

    private var symbolName: String {
        switch item.group {
        case .navigation: "arrow.right.circle"
        case .action: "bolt"
        case .task: "checklist"
        case .agent: "sparkles"
        case .project: "folder"
        case .mcpTool: "puzzlepiece.extension"
        case .plugin: "puzzlepiece"
        case .ask: "text.bubble"
        }
    }
}
