import BethCore

enum PluginSelection {
    case installed(InstalledPlugin)
    case skill(PluginRunnable)
    case marketplace(MarketplacePlugin)

    static func installedKey(_ plugin: InstalledPlugin) -> String { "plugin:" + plugin.pluginId }
    static func skillKey(_ skill: PluginRunnable) -> String { "skill:" + skill.name }
    static func marketplaceKey(_ plugin: MarketplacePlugin) -> String { "market:" + plugin.pluginId }

    static func resolve(key: String?, in folder: PluginFolderIndex?) -> PluginSelection? {
        guard let key, let folder else { return nil }
        if let plugin = folder.plugins.first(where: { installedKey($0) == key }) { return .installed(plugin) }
        if let skill = folder.standaloneSkills.first(where: { skillKey($0) == key }) { return .skill(skill) }
        if let plugin = folder.marketplacePlugins.first(where: { marketplaceKey($0) == key }) { return .marketplace(plugin) }
        return nil
    }
}
