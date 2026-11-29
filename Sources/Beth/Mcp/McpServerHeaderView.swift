import BethCore
import SwiftUI

struct McpServerHeaderView: View {
    let account: CustomAccount
    let state: McpServerState
    let onConnect: () -> Void
    let onConfirm: () -> Void
    var coordinator: McpLoginCoordinator?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(verbatim: ControlCharacterSanitizer.singleLine(account.name))
                    .font(.headline)
                Text(account.kindLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                McpServerStatusView(state: state)
                actionButton
            }
            detail
        }
        .textCase(nil)
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var actionButton: some View {
        switch state {
        case .needsConfirmation:
            Button("Run command…", action: onConfirm)
                .controlSize(.small)
        case .connecting, .needsLogin:
            EmptyView()
        case .connected, .failed:
            Button("Reconnect", action: onConnect)
                .controlSize(.small)
        case .idle, .missingSecret:
            Button("Connect", action: onConnect)
                .controlSize(.small)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch state {
        case .failed(let message, let tail):
            Text(verbatim: ControlCharacterSanitizer.sanitized(message))
                .font(.callout)
                .foregroundStyle(.red)
                .textSelection(.enabled)
            if let tail, !tail.isEmpty {
                DisclosureGroup("Server output") {
                    Text(verbatim: ControlCharacterSanitizer.sanitized(tail))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.caption)
            }
        case .missingSecret:
            Text("A secret value or the URL of this server is missing. Check it in Settings, Accounts.")
                .font(.callout)
                .foregroundStyle(.secondary)
        default:
            EmptyView()
        }
        if let coordinator {
            McpServerLoginView(account: account, state: state, coordinator: coordinator)
        }
    }
}
