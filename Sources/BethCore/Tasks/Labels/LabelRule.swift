import Foundation

public enum LabelColor: String, CaseIterable, Codable, Sendable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case gray

    public var title: String { rawValue.capitalized }
}

public struct LabelRule: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var aliases: [String]
    public var color: LabelColor
    public var notifies: Bool

    public init(name: String, color: LabelColor, aliases: [String] = []) {
        self.id = UUID()
        self.name = name
        self.aliases = aliases
        self.color = color
        self.notifies = false
    }

    public static var defaults: [LabelRule] {
        [
            LabelRule(name: "Blocker", color: .red, aliases: ["blocked"]),
            LabelRule(name: "Critical", color: .red, aliases: ["urgent", "p0"]),
            LabelRule(name: "High", color: .orange, aliases: ["p1"]),
            LabelRule(name: "Medium", color: .yellow, aliases: ["p2"]),
            LabelRule(name: "Low", color: .blue, aliases: ["p3"]),
            LabelRule(name: "Done", color: .green, aliases: ["completed", "resolved"]),
            LabelRule(name: "Closed", color: .gray, aliases: ["canceled", "cancelled"]),
        ]
    }
}
