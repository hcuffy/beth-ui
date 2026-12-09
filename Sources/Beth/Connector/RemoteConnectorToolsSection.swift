import BethCore
import SwiftUI

struct RemoteConnectorToolsSection: View {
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
            "Whatever a tool returns passes through the remote service you connect and may be kept in its chat history or memory. Tools only answer while the connector runs."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
