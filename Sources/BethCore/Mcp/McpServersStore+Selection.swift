import Foundation

public struct McpToolSelection: Equatable, Sendable {
    public let account: CustomAccount
    public let tool: McpToolDescriptor

    public init(account: CustomAccount, tool: McpToolDescriptor) {
        self.account = account
        self.tool = tool
    }
}

extension McpToolSelection: Identifiable {
    public var id: String { "\(account.id.uuidString)/\(tool.name)" }
}

public struct McpResultDisplay: Equatable, Sendable {
    public static let characterLimit = 200_000

    public var text: String
    public var isTruncated: Bool

    public init(text: String, isTruncated: Bool) {
        self.text = text
        self.isTruncated = isTruncated
    }

    public init(result: McpToolResult) {
        var parts: [String] = []
        if !result.text.isEmpty { parts.append(result.text) }
        if let structured = result.structured { parts.append(structured.renderedText) }
        let combined = ControlCharacterSanitizer.sanitized(parts.joined(separator: "\n\n"))
        if combined.count > Self.characterLimit {
            self.init(text: String(combined.prefix(Self.characterLimit)), isTruncated: true)
        } else {
            self.init(text: combined, isTruncated: false)
        }
    }
}

extension McpServersStore {
    public func selection(forToolId toolId: String?) -> McpToolSelection? {
        guard let toolId, let slash = toolId.firstIndex(of: "/"), let serverId = UUID(uuidString: String(toolId[..<slash])) else { return nil }
        let name = String(toolId[toolId.index(after: slash)...])
        guard let account = enabledServers.first(where: { $0.id == serverId }),
            let tool = state(for: serverId).tools.first(where: { $0.name == name })
        else { return nil }
        return McpToolSelection(account: account, tool: tool)
    }

    public func filteredTools(for serverId: UUID, matching query: String) -> [McpToolDescriptor] {
        let tools = state(for: serverId).tools
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return tools }
        return tools.filter { tool in
            [tool.name, tool.title, tool.description].contains { $0?.localizedCaseInsensitiveContains(needle) == true }
        }
    }

    public func visibleToolIds(matching query: String) -> [String] {
        enabledServers.flatMap { account in
            filteredTools(for: account.id, matching: query).map { Self.resultKey(serverId: account.id, toolName: $0.name) }
        }
    }
}
