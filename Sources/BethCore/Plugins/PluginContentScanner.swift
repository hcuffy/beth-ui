import Foundation

struct PluginSkillOwner {
    let configPath: String
    let pluginName: String?
}

enum PluginContentScanner {
    static func fill(_ plugin: InstalledPlugin, configPath: String, budget: inout PluginScanBudget) -> InstalledPlugin {
        var result = plugin
        let root = plugin.installPath
        guard PluginFileReader.isDirectory(root) else { return result }
        let manifest = PluginFileReader.json(atPath: root + "/.claude-plugin/plugin.json") ?? [:]
        result.description = PluginFrontmatter.clean((manifest["description"] as? String) ?? "")
        if result.version.isEmpty { result.version = PluginFrontmatter.clean((manifest["version"] as? String) ?? "") }
        if result.version.isEmpty { result.version = cacheFolderVersion(root: root) }
        result.commands = commands(plugin: plugin, configPath: configPath, budget: &budget)
        result.skills = skills(directory: root + "/skills", owner: PluginSkillOwner(configPath: configPath, pluginName: plugin.name), budget: &budget)
        result.agentCount = PluginFileReader.names(inDirectory: root + "/agents").filter { $0.hasSuffix(".md") }.count
        result.hookNames = hookNames(root: root, manifest: manifest)
        result.hookCount = result.hookNames.count
        result.mcpServerCount = mcpServerNames(root: root, manifest: manifest).count
        return result
    }

    static func mcpServerNames(root: String, manifest: [String: Any]) -> Set<String> {
        let fromFile = (PluginFileReader.json(atPath: root + "/.mcp.json")?["mcpServers"] as? [String: Any]) ?? [:]
        let fromManifest = (manifest["mcpServers"] as? [String: Any]) ?? [:]
        return Set(fromFile.keys).union(fromManifest.keys)
    }

    static func skills(directory: String, owner: PluginSkillOwner, budget: inout PluginScanBudget) -> [PluginRunnable] {
        var result: [PluginRunnable] = []
        for folder in PluginFileReader.names(inDirectory: directory) {
            guard let text = PluginFileReader.text(atPath: directory + "/" + folder + "/SKILL.md") else { continue }
            let fields = PluginFrontmatter.parse(text)
            let name = fields["name"].flatMap { $0.isEmpty ? nil : $0 } ?? folder
            guard PluginNaming.isValidName(name), budget.take() else { continue }
            let invocation = owner.pluginName.map { "/\($0):\(name)" } ?? "/\(name)"
            var runnable = PluginRunnable(
                configPath: owner.configPath, kind: owner.pluginName == nil ? .standaloneSkill : .pluginSkill, name: name, invocation: invocation)
            runnable.description = fields["description"] ?? ""
            result.append(runnable)
        }
        return result
    }

    private static func commands(plugin: InstalledPlugin, configPath: String, budget: inout PluginScanBudget) -> [PluginRunnable] {
        let directory = plugin.installPath + "/commands"
        var result: [PluginRunnable] = []
        for file in PluginFileReader.names(inDirectory: directory) where file.hasSuffix(".md") {
            let name = String(file.dropLast(".md".count))
            guard PluginNaming.isValidName(name), let text = PluginFileReader.text(atPath: directory + "/" + file), budget.take() else { continue }
            let fields = PluginFrontmatter.parse(text)
            var runnable = PluginRunnable(configPath: configPath, kind: .pluginCommand, name: name, invocation: "/\(plugin.name):\(name)")
            runnable.description = fields["description"] ?? ""
            runnable.argumentHint = fields["argument-hint"] ?? ""
            result.append(runnable)
        }
        return result
    }

    static func cacheFolderVersion(root: String) -> String {
        let parts = root.split(separator: "/").map(String.init)
        guard let cache = parts.lastIndex(of: "cache"), parts.count == cache + 4, parts[cache - 1] == "plugins" else { return "" }
        return PluginFrontmatter.clean(parts[cache + 3])
    }

    private static func hookNames(root: String, manifest: [String: Any]) -> [String] {
        let names: [String]
        if let hooks = manifest["hooks"] as? [String: Any] {
            names = Array(((hooks["hooks"] as? [String: Any]) ?? hooks).keys)
        } else if let file = PluginFileReader.json(atPath: root + "/hooks/hooks.json"), let hooks = file["hooks"] as? [String: Any] {
            names = Array(hooks.keys)
        } else {
            names = PluginFileReader.names(inDirectory: root + "/hooks")
        }
        return names.map(PluginFrontmatter.clean).filter { !$0.isEmpty }.sorted()
    }
}
