import Foundation

public enum McpDiscoveryParser {
    public static func parse(data: Data, source: DiscoverySource, includesProjects: Bool = false) -> [DiscoveredMcpServer] {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [] }
        var blocks: [[String: Any]] = []
        if let top = root["mcpServers"] as? [String: Any] { blocks.append(top) }
        if includesProjects, let projects = root["projects"] as? [String: Any] {
            for key in projects.keys.sorted() {
                if let project = projects[key] as? [String: Any], let block = project["mcpServers"] as? [String: Any] {
                    blocks.append(block)
                }
            }
        }
        return blocks.flatMap { block in
            block.keys.sorted().compactMap { name in
                (block[name] as? [String: Any]).flatMap { server(named: name, entry: $0, source: source) }
            }
        }
    }

    private static func server(named name: String, entry: [String: Any], source: DiscoverySource) -> DiscoveredMcpServer? {
        guard CustomAccountValidator.nameMessage(name) == nil, let transport = transport(of: entry) else { return nil }
        return DiscoveredMcpServer(name: name, transport: transport, sources: [source])
    }

    private static func transport(of entry: [String: Any]) -> DiscoveredTransport? {
        let type = (entry["type"] as? String)?.lowercased()
        if let url = entry["url"] as? String, !url.isEmpty, type == nil || ["http", "sse", "streamable-http", "streamablehttp"].contains(type) {
            return .http(url: url, headers: values(entry["headers"]))
        }
        guard type == nil || type == "stdio", let command = entry["command"] as? String, !command.isEmpty else { return nil }
        let arguments = (entry["args"] as? [Any])?.compactMap { $0 as? String } ?? []
        return .stdio(command: command, arguments: arguments, environment: values(entry["env"]))
    }

    private static func values(_ raw: Any?) -> [DiscoveredValue] {
        guard let dictionary = raw as? [String: Any] else { return [] }
        return dictionary.keys.sorted().compactMap { key in
            switch dictionary[key] {
            case let text as String: DiscoveredValue(name: key, value: text)
            case let number as NSNumber: DiscoveredValue(name: key, value: number.stringValue)
            default: nil
            }
        }
    }
}
