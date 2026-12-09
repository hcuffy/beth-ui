import Foundation

public enum LabelMatcher {
    private static let priorityPrefix = "priority"

    public static func forms(of label: String) -> Set<String> {
        let full = normalized(label)
        guard !full.isEmpty else { return [] }
        var forms: Set<String> = [full]
        if let cut = full.lastIndex(where: { $0 == ":" || $0 == "/" }) {
            forms.insert(normalized(String(full[full.index(after: cut)...])))
        }
        if full.hasPrefix(priorityPrefix) {
            let rest = full.dropFirst(priorityPrefix.count).drop { " -_:/".contains($0) }
            forms.insert(String(rest))
        }
        forms.remove("")
        return forms
    }

    public static func matches(_ rule: LabelRule, label: String) -> Bool {
        let wanted = Set(([rule.name] + rule.aliases).map(normalized))
        return !forms(of: label).isDisjoint(with: wanted)
    }

    public static func matches(_ rule: LabelRule, item: WorkItem) -> Bool {
        (item.labels + [item.priority ?? "", item.state]).contains { matches(rule, label: $0) }
    }

    public static func rules(for item: WorkItem, in rules: [LabelRule]) -> [LabelRule] {
        rules.filter { matches($0, item: item) }
    }

    public static func rank(of item: WorkItem, in rules: [LabelRule]) -> Int {
        rules.firstIndex { matches($0, item: item) } ?? rules.count
    }

    private static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
