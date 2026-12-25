import BethCore
import SwiftUI

struct PluginsListView: View {
    let services: PluginsServices
    @Bindable var appModel: AppModel

    private var store: PluginsStore { services.store }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .navigationTitle("Plugins")
        .task {
            await store.refresh()
            store.startWatching()
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search plugins and skills", text: $appModel.filters.plugins)
                    .textFieldStyle(.plain)
                Button {
                    Task { await store.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .tooltip("Rescan")
                .disabled(store.isScanning)
            }
            .padding(8)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
            if store.configs.count > 1 {
                Picker("Config folder", selection: Binding(get: { store.selectedConfigPath }, set: { store.selectedConfigPath = $0 })) {
                    ForEach(store.configs) { config in
                        Text(verbatim: config.label).tag(Optional(config.path))
                    }
                }
            }
        }
        .padding(8)
    }

    @ViewBuilder
    private var content: some View {
        if let folder = store.selectedFolder?.filtered(matching: appModel.filters.plugins) {
            if folder.plugins.isEmpty && folder.standaloneSkills.isEmpty && folder.marketplacePlugins.isEmpty && folder.errors.isEmpty {
                if !appModel.filters.plugins.isEmpty {
                    ContentUnavailableView.search(text: appModel.filters.plugins)
                } else {
                    emptyFolder
                }
            } else {
                list(folder)
            }
        } else if store.hasLoaded {
            ContentUnavailableView(
                SidebarSection.plugins.emptyTitle, systemImage: SidebarSection.plugins.symbolName,
                description: Text("No Claude config folder (~/.claude) was found."))
        } else {
            ProgressView()
                .frame(maxHeight: .infinity)
        }
    }

    private var emptyFolder: some View {
        ContentUnavailableView {
            Label(SidebarSection.plugins.emptyTitle, systemImage: SidebarSection.plugins.symbolName)
        } description: {
            Text(SidebarSection.plugins.emptyDescription)
        }
    }

    private func list(_ folder: PluginFolderIndex) -> some View {
        List(selection: $appModel.selectedPluginId) {
            if !folder.errors.isEmpty {
                Section("Problems") {
                    ForEach(folder.errors, id: \.self) { message in
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }
            if !folder.plugins.isEmpty {
                Section("Plugins") {
                    ForEach(folder.plugins) { plugin in
                        PluginRowView(plugin: plugin).tag(PluginSelection.installedKey(plugin))
                    }
                }
            }
            if !folder.standaloneSkills.isEmpty {
                Section("Skills") {
                    ForEach(folder.standaloneSkills) { skill in
                        PluginSimpleRowView(title: skill.invocation, subtitle: skill.description, detail: "").tag(PluginSelection.skillKey(skill))
                    }
                }
            }
            if !folder.marketplacePlugins.isEmpty {
                Section("Marketplace") {
                    ForEach(folder.marketplacePlugins) { plugin in
                        PluginSimpleRowView(title: plugin.name, subtitle: plugin.description, detail: plugin.marketplace)
                            .tag(PluginSelection.marketplaceKey(plugin))
                    }
                }
            }
        }
    }
}
