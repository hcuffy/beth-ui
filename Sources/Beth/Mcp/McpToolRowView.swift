import BethCore
import SwiftUI

struct McpToolRowView: View {
    let tool: McpToolDescriptor
    var isPinned = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: ControlCharacterSanitizer.singleLine(tool.name))
                    .font(.body.monospaced())
                    .lineLimit(1)
                if let title = tool.title ?? tool.annotations?.title, !title.isEmpty {
                    Text(verbatim: ControlCharacterSanitizer.singleLine(title))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Pinned as widget")
            }
            McpRiskBadge(risk: McpToolRisk.classify(tool))
        }
        .padding(.vertical, 2)
    }
}

struct McpRiskBadge: View {
    let risk: McpToolRisk

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption)
            .foregroundStyle(color)
            .labelStyle(.titleAndIcon)
            .accessibilityLabel(title)
    }

    private var title: String {
        switch risk {
        case .readOnly: "Read only"
        case .write: "Writes"
        case .destructive: "Destructive"
        }
    }

    private var symbol: String {
        switch risk {
        case .readOnly: "eye"
        case .write: "pencil"
        case .destructive: "exclamationmark.octagon.fill"
        }
    }

    private var color: Color {
        switch risk {
        case .readOnly: .secondary
        case .write: .orange
        case .destructive: .red
        }
    }
}
