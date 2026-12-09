import Foundation

public struct WorkItemChange: Equatable, Sendable {
    public var previous: WorkItem?
    public var current: WorkItem

    public init(previous: WorkItem?, current: WorkItem) {
        self.previous = previous
        self.current = current
    }
}

public struct LabelAlert: Equatable, Sendable {
    public var item: WorkItem
    public var ruleName: String
}

public enum LabelAlerts {
    public static func hasAlert(_ item: WorkItem, rules: [LabelRule]) -> Bool {
        rules.contains { $0.notifies && LabelMatcher.matches($0, item: item) }
    }

    public static func alerts(for changes: [WorkItemChange], rules: [LabelRule]) -> [LabelAlert] {
        changes.compactMap { change in
            let gained = rules.first { rule in
                guard rule.notifies, LabelMatcher.matches(rule, item: change.current) else { return false }
                guard let previous = change.previous else { return true }
                return !LabelMatcher.matches(rule, item: previous)
            }
            return gained.map { LabelAlert(item: change.current, ruleName: $0.name) }
        }
    }
}
