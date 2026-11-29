import BethCore
import SwiftUI

struct McpServerStatusView: View {
    let state: McpServerState

    var body: some View {
        HStack(spacing: 4) {
            icon
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var icon: some View {
        switch state {
        case .connected: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .connecting: ProgressView().controlSize(.mini)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        case .needsConfirmation: Image(systemName: "questionmark.circle.fill").foregroundStyle(.orange)
        case .missingSecret: Image(systemName: "key.slash").foregroundStyle(.orange)
        case .needsLogin: Image(systemName: "person.crop.circle.badge.exclamationmark").foregroundStyle(.orange)
        case .idle: Image(systemName: "circle").foregroundStyle(.secondary)
        }
    }

    private var label: String {
        switch state {
        case .connected(_, let tools): tools.count == 1 ? "Connected, 1 tool" : "Connected, \(tools.count) tools"
        case .connecting: "Connecting"
        case .failed: "Failed"
        case .needsConfirmation: "Needs confirmation to run"
        case .missingSecret: "A secret is missing"
        case .needsLogin: "Needs login"
        case .idle: "Not connected"
        }
    }
}
