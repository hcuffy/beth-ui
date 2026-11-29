import BethCore
import SwiftUI

struct PluginEnabledBadge: View {
    let isEnabled: Bool

    var body: some View {
        Label(isEnabled ? "Enabled" : "Disabled", systemImage: isEnabled ? "checkmark.circle.fill" : "minus.circle")
            .font(.caption)
            .foregroundStyle(isEnabled ? .green : .secondary)
    }
}

struct PluginRowView: View {
    let plugin: InstalledPlugin

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(verbatim: plugin.name)
                    .font(.headline)
                    .lineLimit(1)
                if !plugin.version.isEmpty {
                    Text(verbatim: plugin.version)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                PluginEnabledBadge(isEnabled: plugin.isEnabled)
            }
            Text(verbatim: plugin.marketplace)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(verbatim: counts)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var counts: String {
        "\(plugin.skills.count) skills · \(plugin.commands.count) commands · \(plugin.agentCount) agents · \(plugin.hookCount) hooks · \(plugin.mcpServerCount) MCP"
    }
}

struct PluginSimpleRowView: View {
    let title: String
    let subtitle: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(verbatim: title)
                    .font(.headline)
                    .lineLimit(1)
                if !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if !subtitle.isEmpty {
                Text(verbatim: subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}
