import Foundation

public struct PluginMcpSource: Sendable {
    public static let label = "Claude Code plugin"
    public static let rootPlaceholder = "${CLAUDE_PLUGIN_ROOT}"

    private let homeDirectory: String

    public init(homeDirectory: String = NSHomeDirectory()) {
        self.homeDirectory = homeDirectory
    }

    public func servers() -> [DiscoveredMcpServer] {
        let configs = SessionDiscovery(homeDirectory: homeDirectory).configDirectories()
        let plugins = configs.flatMap { PluginIndex.installedPlugins(in: $0) ?? [] }
        var seen = Set<String>()
        return plugins.filter { seen.insert($0.installPath).inserted && PluginFileReader.isDirectory($0.installPath) }.flatMap(servers(of:))
    }

    public func servers(of plugin: InstalledPlugin) -> [DiscoveredMcpServer] {
        let root = plugin.installPath
        let manifest = PluginFileReader.json(atPath: root + "/.claude-plugin/plugin.json") ?? [:]
        let source = DiscoverySource(label: Self.label, scope: .user, path: root + "/.mcp.json")
        var blocks: [[String: Any]] = []
        if let file = PluginFileReader.json(atPath: root + "/.mcp.json") {
            blocks.append((file["mcpServers"] as? [String: Any]) ?? file)
        }
        if let inline = manifest["mcpServers"] as? [String: Any] { blocks.append(inline) }
        return blocks.flatMap { block -> [DiscoveredMcpServer] in
            guard let data = try? JSONSerialization.data(withJSONObject: ["mcpServers": block]) else { return [] }
            return McpDiscoveryParser.parse(data: data, source: source).map { Self.resolvingRoot(in: $0, root: root) }
        }
    }

    static func resolvingRoot(in server: DiscoveredMcpServer, root: String) -> DiscoveredMcpServer {
        var copy = server
        let replace: (String) -> String = { $0.replacingOccurrences(of: rootPlaceholder, with: root) }
        switch server.transport {
        case .stdio(let command, let arguments, let environment):
            let values = environment.map { DiscoveredValue(name: $0.name, value: replace($0.value)) }
            copy.transport = .stdio(command: replace(command), arguments: arguments.map(replace), environment: values)
        case .http:
            break
        }
        return copy
    }
}
