import Foundation

public struct LabelChip: Identifiable, Equatable, Sendable {
    public var text: String
    public var color: LabelColor?
    public var sourceHex: String?

    public var id: String { text.lowercased() }
}

public enum LabelChips {
    public static func chips(for item: WorkItem, rules: [LabelRule]) -> [LabelChip] {
        let priority = item.priority.map { [$0] } ?? []
        let state = rules.contains { LabelMatcher.matches($0, label: item.state) } ? [item.state] : []
        var seen = Set<String>()
        let chips = (priority + item.labels + state).compactMap { label -> (rank: Int, chip: LabelChip)? in
            let text = ControlCharacterSanitizer.singleLine(label)
            guard !text.isEmpty, seen.insert(text.lowercased()).inserted else { return nil }
            let rank = rules.firstIndex { LabelMatcher.matches($0, label: label) }
            let color = rank.map { rules[$0].color }
            return (rank ?? rules.count, LabelChip(text: text, color: color, sourceHex: item.labelColors[label]))
        }
        return chips.enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .map(\.element.chip)
    }
}
