import Foundation

public struct ViewFilters: Equatable, Sendable {
    public var inbox = ""
    public var tasks = ""
    public var mcp = ""
    public var plugins = ""

    public init() {}

    public static func isFilterable(_ section: VoiceSection?) -> Bool {
        switch section {
        case .inbox, .tasks, .mcp, .plugins: true
        default: false
        }
    }

    public mutating func set(_ text: String, for section: VoiceSection) {
        switch section {
        case .inbox: inbox = text
        case .tasks: tasks = text
        case .mcp: mcp = text
        case .plugins: plugins = text
        default: break
        }
    }

    public mutating func clear(_ section: VoiceSection) {
        set("", for: section)
    }
}
