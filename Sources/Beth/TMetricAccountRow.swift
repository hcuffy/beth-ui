import BethCore
import SwiftUI

struct TMetricAccountRow: View {
    let store: TMetricStore
    let customAccountsStore: CustomAccountsStore
    let discoveryStore: McpDiscoveryStore
    @State private var isShowingDiscovery = false
    @State private var addDraft: CustomAccountDraft?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(Integration.tmetric.displayName, systemImage: Integration.tmetric.symbolName)
                    .font(.headline)
                Spacer()
                statusLabel
            }
            Text("Connect via MCP server")
                .font(.subheadline.weight(.semibold))
            Text(Integration.tmetric.tokenHint)
                .font(.callout)
                .foregroundStyle(.secondary)
            Picker("MCP server", selection: serverBinding) {
                Text("None").tag(UUID?.none)
                ForEach(store.selectableServers) { account in
                    Text(account.name).tag(UUID?.some(account.id))
                }
            }
            HStack {
                Button("Import from Claude Code…") { isShowingDiscovery = true }
                Button("Add manually…") { addDraft = Self.manualDraft() }
                    .disabled(customAccountsStore.loadError != nil)
            }
            testRow
        }
        .sheet(isPresented: $isShowingDiscovery) {
            McpDiscoverySheet(store: discoveryStore, tmetricStore: store, focus: .tmetric) { isShowingDiscovery = false }
        }
        .sheet(item: $addDraft) { draft in
            CustomAccountEditSheet(store: customAccountsStore, draft: draft) {
                if customAccountsStore.accounts.contains(where: { $0.id == draft.id }) { store.link(serverId: draft.id) }
                addDraft = nil
            }
        }
    }

    static func manualDraft() -> CustomAccountDraft {
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "Time tracker"
        draft.command = "node"
        draft.argumentEntries = [CustomDraftEntry(value: "/path/to/time-tracking-mcp-server/index.js")]
        var token = CustomDraftEntry()
        token.name = "API_TOKEN"
        token.isSecret = true
        draft.environment = [token]
        return draft
    }

    private var serverBinding: Binding<UUID?> {
        Binding {
            store.linkedAccount?.id
        } set: { newValue in
            store.link(serverId: newValue)
        }
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch store.state {
        case .connected(let toolCount):
            Label("Connected, \(toolCount) tools", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).lineLimit(2)
        case .connecting:
            Label("Connecting…", systemImage: "ellipsis.circle").foregroundStyle(.secondary)
        case .needsConfirmation:
            Label("Needs confirmation", systemImage: "questionmark.circle").foregroundStyle(.orange)
        case .serverMissing:
            Label("Server not found", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        case .idle:
            Label("Not connected yet", systemImage: "circle.dashed").foregroundStyle(.secondary)
        case .notLinked:
            Label("Not set", systemImage: "circle.dashed").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var testRow: some View {
        if case .needsConfirmation(let line) = store.state {
            Text("Beth will run: \(line)")
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
        }
        HStack {
            if case .needsConfirmation = store.state {
                Button("Run and test") {
                    Task {
                        await store.confirmCommandAndRefresh(); await store.runTest()
                    }
                }
            } else {
                Button("Test") { Task { await store.runTest() } }
                    .disabled(store.linkedAccount == nil || store.isTesting)
            }
            if store.isTesting { ProgressView().controlSize(.small) }
        }
        if let result = store.testResult { CustomTestResultView(result: result) }
    }
}
