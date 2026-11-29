import Foundation

public enum PluginIndex {
    public static let maximumPlugins = 500
    public static let maximumRunnables = 2000

    public static func scan(_ configs: [ConfigDirectory]) -> [PluginFolderIndex] {
        configs.map(scan)
    }

    public static func scan(_ config: ConfigDirectory) -> PluginFolderIndex {
        var index = PluginFolderIndex(config: config)
        var budget = PluginScanBudget(remaining: maximumRunnables)
        readInstalled(config, into: &index, budget: &budget)
        index.standaloneSkills = PluginContentScanner.skills(
            directory: config.path + "/skills", owner: PluginSkillOwner(configPath: config.path, pluginName: nil), budget: &budget)
        PluginMarketplaceScanner.read(config, into: &index)
        return index
    }

    private static func readInstalled(_ config: ConfigDirectory, into index: inout PluginFolderIndex, budget: inout PluginScanBudget) {
        guard let plugins = installedPlugins(in: config) else {
            index.errors.append("installed_plugins.json could not be read.")
            return
        }
        index.plugins = plugins.map { PluginContentScanner.fill($0, configPath: config.path, budget: &budget) }
    }

    public static func installedPlugins(in config: ConfigDirectory) -> [InstalledPlugin]? {
        let path = config.path + "/plugins/installed_plugins.json"
        guard PluginFileReader.exists(path) else { return [] }
        guard let root = PluginFileReader.json(atPath: path), let entries = root["plugins"] as? [String: Any] else { return nil }
        let enabled = (PluginFileReader.json(atPath: config.settingsPath)?["enabledPlugins"] as? [String: Any]) ?? [:]
        return entries.keys.sorted().prefix(maximumPlugins).compactMap { key in
            installed(key: key, value: entries[key], isEnabled: (enabled[key] as? Bool) == true)
        }
    }

    private static func installed(key: String, value: Any?, isEnabled: Bool) -> InstalledPlugin? {
        let parts = key.split(separator: "@", maxSplits: 1).map(String.init)
        guard parts.count == 2, PluginNaming.isValidName(parts[0]), PluginNaming.isValidName(parts[1]) else { return nil }
        let installs = value as? [[String: Any]] ?? []
        guard let install = installs.first(where: { ($0["scope"] as? String) == "user" }) ?? installs.first,
            let installPath = install["installPath"] as? String, installPath.hasPrefix("/")
        else { return nil }
        let version = PluginFrontmatter.clean((install["version"] as? String) ?? "")
        let scope = PluginFrontmatter.clean((install["scope"] as? String) ?? "")
        var plugin = InstalledPlugin(name: parts[0], marketplace: parts[1], version: version, scope: scope, installPath: installPath)
        plugin.isEnabled = isEnabled
        return plugin
    }
}

struct PluginScanBudget {
    var remaining: Int

    mutating func take() -> Bool {
        guard remaining > 0 else { return false }
        remaining -= 1
        return true
    }
}
