import BethCore
import SwiftUI

struct McpDiscoveryRowView: View {
    let server: DiscoveredMcpServer
    let hasNameClash: Bool
    @Binding var isSelected: Bool

    var body: some View {
        Toggle(isOn: $isSelected) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(server.name).font(.headline)
                    badge(server.transport.badge)
                    if server.isAlreadyAdded { badge("already added") }
                    ForEach(server.sources.dropFirst(), id: \.self) { source in
                        badge(source.label)
                    }
                }
                Text(server.transport.summaryLine)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .textSelection(.enabled)
                ForEach(server.transport.values, id: \.name) { value in
                    Text("\(value.name) = \(value.preview)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if hasNameClash {
                    Text("Another server with this name has a different configuration.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .toggleStyle(.checkbox)
        .disabled(server.isAlreadyAdded)
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary, in: .capsule)
    }
}
