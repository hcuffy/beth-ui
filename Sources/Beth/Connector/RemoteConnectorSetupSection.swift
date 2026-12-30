import AppKit
import BethCore
import SwiftUI

struct RemoteConnectorSetupSection: View {
    let host: ConnectorHost
    var pasteboard = NSPasteboard.general

    private struct CopyAction {
        let isEnabled: Bool
        let text: () -> String?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            valueRow(
                title: "URL", text: endpoint ?? "Enter the public URL above.",
                copy: CopyAction(isEnabled: endpoint != nil) { endpoint })
            valueRow(
                title: "Header", text: "Authorization: Bearer ••••••••",
                copy: CopyAction(isEnabled: host.tokenStatus.hasToken) { header })
            Text(
                "In your remote MCP client, add a custom remote MCP server. Use Streamable HTTP, paste the URL, and send the header with the access token. Then pick the tools it may use below."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var endpoint: String? {
        ConnectorEndpoint.endpoint(for: host.settings.publicUrl)
    }

    private var header: String? {
        host.tokens.current().map { "Authorization: Bearer \($0)" }
    }

    private func valueRow(title: String, text: String, copy: CopyAction) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(text).font(.system(.callout, design: .monospaced)).textSelection(.enabled).lineLimit(2)
            }
            Spacer()
            Button("Copy") {
                guard let value = copy.text() else { return }
                pasteboard.clearContents()
                pasteboard.setString(value, forType: .string)
            }
            .disabled(!copy.isEnabled)
        }
    }
}
