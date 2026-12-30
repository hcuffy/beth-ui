import Foundation

public enum PaletteGroup: Int, CaseIterable, Sendable, Comparable {
    case navigation
    case action
    case task
    case agent
    case project
    case mcpTool
    case plugin
    case ask

    public static func < (lhs: PaletteGroup, rhs: PaletteGroup) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct PaletteItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let group: PaletteGroup
    public var subtitle: String?
    public var shortcut: String?
    public var keywords: [String]

    public init(id: String, title: String, group: PaletteGroup) {
        self.id = id
        self.title = title
        self.group = group
        subtitle = nil
        shortcut = nil
        keywords = []
    }

    public func adding(subtitle: String? = nil, shortcut: String? = nil, keywords: [String] = []) -> PaletteItem {
        var copy = self
        copy.subtitle = subtitle
        copy.shortcut = shortcut
        copy.keywords = keywords
        return copy
    }
}

extension PaletteItem {
    public func isListed(hasTerminalTabs: Bool) -> Bool {
        hasTerminalTabs || id != "action:close-tab"
    }
}
