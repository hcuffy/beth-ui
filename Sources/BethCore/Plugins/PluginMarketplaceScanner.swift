import Foundation

enum PluginMarketplaceScanner {
    static func read(_ config: ConfigDirectory, into index: inout PluginFolderIndex) {
        let path = config.path + "/plugins/known_marketplaces.json"
        guard PluginFileReader.exists(path) else { return }
        guard let root = PluginFileReader.json(atPath: path) else {
            index.errors.append("known_marketplaces.json could not be read.")
            return
        }
        let installed = Set(index.plugins.map(\.pluginId))
        for marketplace in root.keys.sorted() where PluginNaming.isValidName(marketplace) {
            guard let entry = root[marketplace] as? [String: Any], let location = entry["installLocation"] as? String, location.hasPrefix("/"),
                let catalog = PluginFileReader.json(atPath: location + "/.claude-plugin/marketplace.json"),
                let listed = catalog["plugins"] as? [[String: Any]]
            else { continue }
            for item in listed {
                guard index.marketplacePlugins.count < PluginIndex.maximumPlugins, let name = item["name"] as? String,
                    PluginNaming.isValidName(name), !installed.contains(name + "@" + marketplace)
                else { continue }
                index.marketplacePlugins.append(
                    MarketplacePlugin(
                        name: name, marketplace: marketplace, description: PluginFrontmatter.clean((item["description"] as? String) ?? ""),
                        version: PluginFrontmatter.clean((item["version"] as? String) ?? "")))
            }
        }
    }
}
