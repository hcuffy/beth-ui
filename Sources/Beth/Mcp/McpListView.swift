import BethCore
import SwiftUI

struct McpListView: View {
    let services: McpRunnerServices
    @Bindable var appModel: AppModel
    @State private var confirmingId: UUID?

    private var store: McpServersStore { services.store }

    var body: some View {
        VStack(spacing: 0) {
            searchRow
            content
        }
        .navigationTitle("MCP")
        .task { await store.connectAll() }
        .onChange(of: store.enabledServers) { Task { await store.connectAll() } }
        .confirmationDialog(
            "Run this command?",
            isPresented: Binding(get: { confirmingId != nil }, set: { if !$0 { confirmingId = nil } }),
            presenting: confirmingId
        ) { id in
            Button("Run") { Task { await store.confirmAndConnect(id: id) } }
        } message: { id in
            Text(verbatim: ControlCharacterSanitizer.sanitized(commandLine(for: id)))
        }
    }

    private var searchRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search tools", text: $appModel.filters.mcp)
                .textFieldStyle(.plain)
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .padding(8)
    }

    @ViewBuilder
    private var content: some View {
        if store.enabledServers.isEmpty {
            ContentUnavailableView {
                Label(SidebarSection.mcp.emptyTitle, systemImage: SidebarSection.mcp.symbolName)
            } description: {
                Text(SidebarSection.mcp.emptyDescription)
            } actions: {
                Button("Add or discover servers") {
                    ActivationPolicy.bringToFront()
                    appModel.settingsTab = .accounts
                    appModel.selection = .settings
                }
            }
        } else if isSearching && store.visibleToolIds(matching: appModel.filters.mcp).isEmpty {
            ContentUnavailableView.search(text: appModel.filters.mcp)
        } else {
            serverList
        }
    }

    private var serverList: some View {
        List(selection: $appModel.selectedMcpToolId) {
            ForEach(store.enabledServers) { account in
                Section {
                    ForEach(store.filteredTools(for: account.id, matching: appModel.filters.mcp)) { tool in
                        McpToolRowView(tool: tool, isPinned: services.widgets.isPinned(serverId: account.id, toolName: tool.name))
                            .tag(McpServersStore.resultKey(serverId: account.id, toolName: tool.name))
                    }
                } header: {
                    McpServerHeaderView(
                        account: account, state: store.state(for: account.id),
                        onConnect: { Task { await store.reconnect(id: account.id) } },
                        onConfirm: { confirmingId = account.id }, coordinator: store.loginCoordinator)
                }
            }
        }
        .onKeyPress(phases: .down) { press in
            handle(press)
        }
    }

    private var isSearching: Bool {
        !appModel.filters.mcp.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func commandLine(for id: UUID) -> String {
        if case .needsConfirmation(let line) = store.state(for: id) { line } else { "" }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isEmpty else { return .ignored }
        let ids = store.visibleToolIds(matching: appModel.filters.mcp)
        switch press.characters {
        case "j", "k":
            guard !ids.isEmpty else { return .ignored }
            let offset = press.characters == "j" ? 1 : -1
            guard let current = appModel.selectedMcpToolId.flatMap({ ids.firstIndex(of: $0) }) else {
                appModel.selectedMcpToolId = ids.first
                return .handled
            }
            appModel.selectedMcpToolId = ids[min(max(current + offset, 0), ids.count - 1)]
            return .handled
        default:
            guard press.key == .return else { return .ignored }
            appModel.selectedMcpToolId = appModel.selectedMcpToolId ?? ids.first
            return .handled
        }
    }
}
