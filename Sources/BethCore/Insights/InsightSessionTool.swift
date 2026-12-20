import Foundation

public enum InsightSessionTool: String, Codable, CaseIterable, Comparable, Sendable {
    case claudeCode
    case t3Code
    case cursor
    case codex

    public var title: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .t3Code: "T3 Code"
        case .cursor: "Cursor"
        case .codex: "Codex"
        }
    }

    public static func < (left: InsightSessionTool, right: InsightSessionTool) -> Bool {
        (allCases.firstIndex(of: left) ?? 0) < (allCases.firstIndex(of: right) ?? 0)
    }

    public static func names(_ tools: [InsightSessionTool]) -> String {
        let titles = Set(tools).sorted().map(\.title)
        switch titles.count {
        case 0: return ""
        case 1: return titles[0]
        default: return titles.dropLast().joined(separator: ", ") + " and " + (titles.last ?? "")
        }
    }
}
