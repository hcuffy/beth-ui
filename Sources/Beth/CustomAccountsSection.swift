import BethCore
import SwiftUI

struct CustomAccountsSection: View {
    let store: CustomAccountsStore
    let discoveryStore: McpDiscoveryStore
    let tmetricStore: TMetricStore
    @State private var editing: CustomAccountDraft?
    @State private var isShowingDiscovery = false

    var body: some View {
        Section {
            if let loadError = store.loadError {
                Label(loadError, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            if store.accounts.isEmpty {
                Text("No custom accounts yet. Add a service with a token, or an MCP server.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(store.accounts) { account in
                CustomAccountRowView(account: account, store: store) {
                    editing = CustomAccountDraft(account: account)
                }
            }
        } header: {
            HStack {
                Text("Custom")
                Spacer()
                Button("Discover…") { isShowingDiscovery = true }
                    .disabled(store.loadError != nil)
                Menu("Add…") {
                    Button("Custom service…") { editing = CustomAccountDraft(kind: .service) }
                    Button("Custom MCP server…") { editing = CustomAccountDraft(kind: .mcpStdio) }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(store.loadError != nil)
            }
        }
        .sheet(isPresented: $isShowingDiscovery) {
            McpDiscoverySheet(store: discoveryStore, tmetricStore: tmetricStore, focus: nil) { isShowingDiscovery = false }
        }
        .sheet(item: $editing) { draft in
            CustomAccountEditSheet(store: store, draft: draft) { editing = nil }
        }
    }
}
