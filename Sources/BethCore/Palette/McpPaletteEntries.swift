import Foundation

public enum McpPaletteAction: Equatable, Sendable {
    case runTool(serverId: UUID, toolName: String)
    case connect(serverId: UUID)
    case needsLogin(serverId: UUID)
    case refreshWidget(id: UUID)
}

public struct McpPaletteEntry: Equatable, Sendable {
    public let item: PaletteItem
    public let action: McpPaletteAction
}

public enum McpPaletteEntries {
    public static let titleLimit = 80

    @MainActor
    public static func entries(servers: McpServersStore, widgets: McpWidgetsStore) -> [McpPaletteEntry] {
        serverEntries(servers) + widgetEntries(widgets)
    }

    @MainActor
    static func serverEntries(_ servers: McpServersStore) -> [McpPaletteEntry] {
        servers.enabledServers.flatMap { account -> [McpPaletteEntry] in
            let serverName = clean(account.name)
            switch servers.state(for: account.id) {
            case .connected(_, let tools):
                return tools.map { tool in
                    let key = McpServersStore.resultKey(serverId: account.id, toolName: tool.name)
                    let item = PaletteItem(id: "mcp:\(key)", title: "\(serverName): \(clean(tool.name))", group: .mcpTool)
                        .adding(subtitle: tool.title.map(clean), keywords: ["mcp", "tool", "run"])
                    return McpPaletteEntry(item: item, action: .runTool(serverId: account.id, toolName: tool.name))
                }
            case .connecting:
                return []
            case .needsLogin:
                let item = PaletteItem(id: "mcp-login:\(account.id.uuidString)", title: "\(serverName): needs login", group: .mcpTool)
                    .adding(subtitle: McpLoginCoordinator.unavailableMessage, keywords: ["mcp", "server", "login"])
                return [McpPaletteEntry(item: item, action: .needsLogin(serverId: account.id))]
            default:
                let item = PaletteItem(id: "mcp-connect:\(account.id.uuidString)", title: "Connect \(serverName)", group: .mcpTool)
                    .adding(keywords: ["mcp", "server", "start"])
                return [McpPaletteEntry(item: item, action: .connect(serverId: account.id))]
            }
        }
    }

    @MainActor
    static func widgetEntries(_ widgets: McpWidgetsStore) -> [McpPaletteEntry] {
        widgets.widgets.map { widget in
            let item = PaletteItem(id: "mcp-widget:\(widget.id.uuidString)", title: "Refresh \(clean(widget.title))", group: .mcpTool)
                .adding(keywords: ["mcp", "widget", "pinned", "reload"])
            return McpPaletteEntry(item: item, action: .refreshWidget(id: widget.id))
        }
    }

    static func clean(_ text: String) -> String {
        String(ControlCharacterSanitizer.singleLine(text).prefix(titleLimit))
    }
}
