import BethCore
import SwiftUI

struct GrokBotToolsSection: View {
    @Bindable var settings: ConnectorSettings

    var body: some View {
        ForEach(ConnectorTools.all) { tool in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Toggle(
                        isOn: Binding(get: { settings.isToolEnabled(tool) }, set: { settings.setTool(tool, isEnabled: $0) })
                    ) {
                        HStack(spacing: 6) {
                            Text(tool.title)
                            Text(tool.isWrite ? "Write" : "Read")
                                .font(.caption2)
                                .padding(.horizontal, 5)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                }
                Text(tool.description).font(.caption).foregroundStyle(.secondary)
            }
        }
        Picker("Detail of the read tools (Get agent status, List today)", selection: $settings.todayDetail) {
            ForEach(ConnectorDetail.allCases) { detail in Text(detail.title).tag(detail) }
        }
        Text(
            "Whatever a tool returns passes the Grok Bot and X servers and may be kept in chat history or bot memory. Finance, health and kids data get no tool. Tools only answer while the connector runs."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
