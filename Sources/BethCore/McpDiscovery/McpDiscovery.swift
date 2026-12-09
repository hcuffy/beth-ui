import Foundation

public struct McpDiscovery: Sendable {
    private let homeDirectory: String
    private let projectFolders: [String]
    private let runningConfigPaths: [String]

    public init(homeDirectory: String = NSHomeDirectory(), projectFolders: [String] = [], runningConfigPaths: [String] = []) {
        self.homeDirectory = homeDirectory
        self.projectFolders = projectFolders
        self.runningConfigPaths = runningConfigPaths
    }

    public func sourceFiles() -> [McpDiscoveryFile] {
        var files: [McpDiscoveryFile] = []
        let defaultSource = DiscoverySource(label: "Claude · default", scope: .user, path: home(".claude.json"))
        files.append(McpDiscoveryFile(source: defaultSource, includesProjects: true))
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: homeDirectory)) ?? []).sorted()
        for name in names where name.hasPrefix(".claude-") && name.count > ".claude-".count {
            let path = home(name + "/.claude.json")
            let label = "Claude · " + name.dropFirst(".claude-".count)
            files.append(McpDiscoveryFile(source: DiscoverySource(label: label, scope: .user, path: path), includesProjects: true))
        }
        let covered = Set(files.map(\.source.path))
        let discovery = SessionDiscovery(homeDirectory: homeDirectory)
        for config in discovery.configDirectories(runningConfigPaths: runningConfigPaths) where !config.isDefault {
            let path = config.path + "/.claude.json"
            guard !covered.contains(path) else { continue }
            files.append(
                McpDiscoveryFile(source: DiscoverySource(label: "Claude · " + config.label, scope: .user, path: path), includesProjects: true))
        }
        files.append(McpDiscoveryFile(source: DiscoverySource(label: "Cursor", scope: .user, path: home(".cursor/mcp.json"))))
        let desktopPath = home("Library/Application Support/Claude/claude_desktop_config.json")
        files.append(McpDiscoveryFile(source: DiscoverySource(label: "Claude Desktop", scope: .user, path: desktopPath)))
        for folder in projectFolders {
            let label = "Project · " + (folder as NSString).lastPathComponent
            let path = (folder as NSString).appendingPathComponent(".mcp.json")
            files.append(McpDiscoveryFile(source: DiscoverySource(label: label, scope: .project, path: path)))
        }
        return files
    }

    public func scan() -> [DiscoveredMcpServer] {
        var found: [DiscoveredMcpServer] = []
        for file in sourceFiles() {
            guard FileManager.default.isReadableFile(atPath: file.source.path), let data = FileManager.default.contents(atPath: file.source.path)
            else { continue }
            found += McpDiscoveryParser.parse(data: data, source: file.source, includesProjects: file.includesProjects)
        }
        found += PluginMcpSource(homeDirectory: homeDirectory).servers()
        return Self.merge(found)
    }

    public static func merge(_ servers: [DiscoveredMcpServer]) -> [DiscoveredMcpServer] {
        var merged: [DiscoveredMcpServer] = []
        var indexByIdentity: [String: Int] = [:]
        for server in servers {
            if let index = indexByIdentity[server.transport.identity] {
                for source in server.sources where !merged[index].sources.contains(source) { merged[index].sources.append(source) }
            } else {
                indexByIdentity[server.transport.identity] = merged.count
                merged.append(server)
            }
        }
        return merged
    }

    public static func markAlreadyAdded(_ servers: [DiscoveredMcpServer], existing: [CustomAccount]) -> [DiscoveredMcpServer] {
        let identities = Set(
            existing.compactMap { account -> String? in
                guard case .mcp(let config) = account.kind else { return nil }
                switch config.transport {
                case .stdio(let command, let arguments, _):
                    let marked = arguments.map { argument -> String in
                        if case .plain(let text) = argument { text } else { DiscoveredTransport.secretMarker }
                    }
                    return (["stdio", command] + marked).joined(separator: "\u{1F}")
                case .http(let url, _): return DiscoveredTransport.http(url: url, headers: []).identity
                }
            })
        return servers.map { server in
            var copy = server
            copy.isAlreadyAdded = identities.contains(server.transport.storedIdentity)
            return copy
        }
    }

    private func home(_ relative: String) -> String {
        (homeDirectory as NSString).appendingPathComponent(relative)
    }
}

public struct McpDiscoveryFile: Equatable, Sendable {
    public var source: DiscoverySource
    public var includesProjects = false

    public init(source: DiscoverySource, includesProjects: Bool = false) {
        self.source = source
        self.includesProjects = includesProjects
    }
}
