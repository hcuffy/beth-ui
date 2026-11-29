import Foundation

extension PluginFolderIndex {
    public func filtered(matching query: String) -> PluginFolderIndex {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return self }
        var copy = self
        copy.plugins = plugins.filter { plugin in
            let runnables = plugin.commands + plugin.skills
            return Self.matches(needle, [plugin.name, plugin.marketplace, plugin.description] + runnables.flatMap { [$0.name, $0.description] })
        }
        copy.standaloneSkills = standaloneSkills.filter { Self.matches(needle, [$0.name, $0.description]) }
        copy.marketplacePlugins = marketplacePlugins.filter { Self.matches(needle, [$0.name, $0.marketplace, $0.description]) }
        return copy
    }

    private static func matches(_ needle: String, _ texts: [String]) -> Bool {
        texts.contains { $0.lowercased().contains(needle) }
    }
}
