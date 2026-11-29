import BethCore
import SwiftUI

struct PluginDetailView: View {
    let services: PluginsServices
    let selection: PluginSelection
    let config: ConfigDirectory

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch selection {
                case .installed(let plugin): installed(plugin)
                case .skill(let skill): standalone(skill)
                case .marketplace(let plugin): marketplace(plugin)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func installed(_ plugin: InstalledPlugin) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            header(title: plugin.name, subtitle: "\(plugin.marketplace) · \(plugin.version)", description: plugin.description)
            PluginEnabledBadge(isEnabled: plugin.isEnabled)
            manageButtons(plugin)
            if !plugin.commands.isEmpty { runnableSection("Commands", plugin.commands) }
            if !plugin.skills.isEmpty { runnableSection("Skills", plugin.skills) }
            Text("\(plugin.agentCount) agents · \(plugin.hookCount) hooks · \(plugin.mcpServerCount) MCP servers")
                .foregroundStyle(.secondary)
            if !plugin.hookNames.isEmpty {
                Text(verbatim: "Hooks: " + plugin.hookNames.joined(separator: ", "))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }

    private func standalone(_ skill: PluginRunnable) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            header(title: skill.invocation, subtitle: "Standalone skill", description: skill.description)
            runButton(skill)
        }
    }

    private func marketplace(_ plugin: MarketplacePlugin) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            header(title: plugin.name, subtitle: "\(plugin.marketplace) · \(plugin.version)", description: plugin.description)
            Button("Install…") { act(.install, plugin.pluginId) }
                .buttonStyle(.borderedProminent)
        }
    }

    private func header(title: String, subtitle: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title)
                .font(.title2.weight(.semibold))
            Text(verbatim: subtitle)
                .foregroundStyle(.secondary)
            if !description.isEmpty {
                Text(verbatim: description)
                    .textSelection(.enabled)
            }
        }
    }

    private func manageButtons(_ plugin: InstalledPlugin) -> some View {
        HStack {
            Button("Details") { act(.details, plugin.pluginId) }
            Button(plugin.isEnabled ? "Disable…" : "Enable…") { act(plugin.isEnabled ? .disable : .enable, plugin.pluginId) }
            Button("Update…") { act(.update, plugin.pluginId) }
            Button("Configure…") { act(.configure, plugin.pluginId) }
            Button("Uninstall…", role: .destructive) { act(.uninstall, plugin.pluginId) }
        }
    }

    private func runnableSection(_ title: String, _ items: [PluginRunnable]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            ForEach(items) { item in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: item.invocation + (item.argumentHint.isEmpty ? "" : " " + item.argumentHint))
                            .font(.callout.monospaced())
                        if !item.description.isEmpty {
                            Text(verbatim: item.description)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    runButton(item)
                }
            }
        }
    }

    private func runButton(_ item: PluginRunnable) -> some View {
        Button("Run…") { services.appModel.pluginRun = item }
    }

    private func act(_ action: PluginAction, _ pluginId: String) {
        guard let plan = try? PluginCommandPlan(action: action, pluginId: pluginId, config: config) else { return }
        services.appModel.pluginAction = plan
    }
}
