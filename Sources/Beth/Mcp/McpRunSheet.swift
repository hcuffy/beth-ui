import BethCore
import SwiftUI

struct McpRunSheet: View {
    let services: McpRunnerServices
    let target: McpSheetTarget
    @State private var isConfirming = false
    @Environment(\.dismiss) private var dismiss

    private var store: McpServersStore { services.store }
    private var account: CustomAccount? { store.enabledServers.first { $0.id == target.serverId } }
    private var state: McpServerState { store.state(for: target.serverId) }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            content
        }
        .frame(width: 640, height: 560)
        .task { await store.connect(id: target.serverId) }
        .onChange(of: state) { if target.toolName == nil, case .connected = state { dismiss() } }
        .confirmationDialog("Run this command?", isPresented: $isConfirming) {
            Button("Run") { Task { await store.confirmAndConnect(id: target.serverId) } }
        } message: {
            Text(verbatim: ControlCharacterSanitizer.sanitized(commandLine))
        }
        .onExitCommand { dismiss() }
    }

    private var commandLine: String {
        if case .needsConfirmation(let line) = state { line } else { "" }
    }

    private var topBar: some View {
        HStack {
            Text(verbatim: ControlCharacterSanitizer.singleLine(account?.name ?? "MCP server"))
                .font(.headline)
            Spacer()
            Button("Open in MCP section") {
                services.openInSection(target)
                dismiss()
            }
            Button("Close") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(12)
    }

    @ViewBuilder
    private var content: some View {
        if let account {
            if case .connected(_, let tools) = state, let name = target.toolName {
                if let tool = tools.first(where: { $0.name == name }) {
                    McpToolDetailView(services: services, selection: McpToolSelection(account: account, tool: tool))
                } else {
                    unavailable("The server no longer offers this tool.")
                }
            } else {
                connectPanel(account)
            }
        } else {
            unavailable("This server is no longer enabled.")
        }
    }

    private func connectPanel(_ account: CustomAccount) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            McpServerHeaderView(
                account: account, state: state,
                onConnect: { Task { await store.reconnect(id: account.id) } }, onConfirm: { isConfirming = true }, coordinator: store.loginCoordinator
            )
            Text("Connect this server first. Then the tool runs here with the same confirmations as in the MCP section.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(16)
    }

    private func unavailable(_ message: String) -> some View {
        ContentUnavailableView(message, systemImage: "puzzlepiece.extension")
    }
}
