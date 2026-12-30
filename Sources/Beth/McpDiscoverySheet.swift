import BethCore
import SwiftUI

struct McpDiscoverySheet: View {
    let store: McpDiscoveryStore
    let tmetricStore: TMetricStore
    let focus: Integration?
    let onClose: () -> Void
    @State private var report: McpImportReport?
    @State private var linkedIds: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            Text("Import MCP servers")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            Divider()
            if let report {
                McpImportResultView(report: report, tmetricStore: tmetricStore, linkedIds: $linkedIds)
            } else {
                list
            }
            Divider()
            footer
        }
        .frame(width: 620, height: 560)
        .task {
            await store.scan()
            if focus != nil {
                store.selection = Set(store.visibleServers.filter { !$0.isAlreadyAdded && McpDiscoveryStore.isPrioritized($0, focus) }.map(\.id))
            }
        }
    }

    private var list: some View {
        List {
            if store.isScanning {
                ProgressView("Scanning…")
            } else if store.visibleServers.isEmpty {
                Text("No MCP servers were found in your Claude Code, Cursor, Claude Desktop or project files.")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.groups(prioritizing: focus), id: \.label) { group in
                Section(group.label) {
                    ForEach(group.servers) { server in
                        McpDiscoveryRowView(server: server, hasNameClash: store.nameHasClash(server), isSelected: selectionBinding(server.id))
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            if report == nil {
                Button("Select all") { store.selectAll() }
                Button("Select none") { store.selection = [] }
                Button("Re-scan") { Task { await store.scan(hidingAdded: true) } }
                    .disabled(store.isScanning)
            }
            Spacer()
            if report == nil {
                Button("Cancel", role: .cancel, action: onClose).keyboardShortcut(.cancelAction)
                Button("Import \(store.selection.count) server\(store.selection.count == 1 ? "" : "s")") {
                    report = store.importSelected()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(store.selection.isEmpty)
            } else {
                Button("Done", action: onClose).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }

    private func selectionBinding(_ id: String) -> Binding<Bool> {
        Binding {
            store.selection.contains(id)
        } set: { isOn in
            if isOn { store.selection.insert(id) } else { store.selection.remove(id) }
        }
    }
}

struct McpImportResultView: View {
    let report: McpImportReport
    let tmetricStore: TMetricStore
    @Binding var linkedIds: Set<UUID>

    var body: some View {
        Form {
            Section("Imported") {
                ForEach(report.imported, id: \.accountId) { imported in
                    HStack {
                        Label(imported.accountName, systemImage: "checkmark.circle.fill")
                        Spacer()
                        if McpKnownIntegrations.integration(for: imported.server) == .tmetric, TMetricStore.canLink(imported.server) {
                            if linkedIds.contains(imported.accountId) {
                                Text("Used for TMetric").foregroundStyle(.secondary)
                            } else {
                                Button("Use for TMetric") {
                                    tmetricStore.link(serverId: imported.accountId)
                                    linkedIds.insert(imported.accountId)
                                }
                            }
                        }
                    }
                }
                if report.imported.isEmpty { Text("Nothing was imported.").foregroundStyle(.secondary) }
            }
            if !report.failures.isEmpty {
                Section("Not imported") {
                    ForEach(report.failures, id: \.self) { Text($0).foregroundStyle(.red) }
                }
            }
        }
        .formStyle(.grouped)
    }
}
