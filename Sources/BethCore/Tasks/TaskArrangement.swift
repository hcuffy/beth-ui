import Foundation

public enum TaskSort: String, CaseIterable, Sendable {
    case updated
    case created
    case assigned
    case priority
    case project
    case connection

    public var title: String {
        switch self {
        case .updated: "Last modified"
        case .created: "Created"
        case .assigned: "Assigned"
        case .priority: "Priority label"
        case .project: "Project"
        case .connection: "Connection"
        }
    }
}

public struct TaskSection: Identifiable, Equatable, Sendable {
    public var title: String
    public var items: [WorkItem]

    public var id: String { title }
}

public struct TaskArrangement: Sendable {
    public var sort: TaskSort
    public var isReversed: Bool
    public var rules: [LabelRule]

    public init(sort: TaskSort, isReversed: Bool, rules: [LabelRule]) {
        self.sort = sort
        self.isReversed = isReversed
        self.rules = rules
    }

    public func sections(of items: [WorkItem], isHighlighted: (WorkItem) -> Bool = { _ in false }) -> [TaskSection] {
        var ordered = items.sorted(by: precedes)
        if isReversed { ordered.reverse() }
        if sort == .updated, !isReversed { ordered = TaskListGrouping.highlightedFirst(ordered, isHighlighted: isHighlighted) }
        switch sort {
        case .updated, .created, .assigned, .priority:
            return TaskListGrouping.groups(ordered).map { TaskSection(title: $0.title, items: $0.items) }
        case .project:
            return named(ordered) { $0.projectPath ?? "No project" }
        case .connection:
            return named(ordered) { $0.source.displayName }
        }
    }

    public static func adjacentId(in sections: [TaskSection], from currentId: String?, offset: Int) -> String? {
        let ordered = sections.flatMap(\.items)
        guard !ordered.isEmpty else { return nil }
        guard let currentId, let index = ordered.firstIndex(where: { $0.id == currentId }) else {
            return offset >= 0 ? ordered.first?.id : ordered.last?.id
        }
        return ordered[min(max(index + offset, 0), ordered.count - 1)].id
    }

    private func named(_ items: [WorkItem], by title: (WorkItem) -> String) -> [TaskSection] {
        let grouped = Dictionary(grouping: items, by: title)
        let titles = grouped.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return (isReversed ? titles.reversed() : titles).map { TaskSection(title: $0, items: grouped[$0] ?? []) }
    }

    private func precedes(_ first: WorkItem, _ second: WorkItem) -> Bool {
        switch sort {
        case .created where first.createdAt != second.createdAt:
            return first.createdAt > second.createdAt
        case .assigned where first.assignedAt != second.assignedAt:
            return first.assignedAt > second.assignedAt
        case .priority:
            let ranks = (LabelMatcher.rank(of: first, in: rules), LabelMatcher.rank(of: second, in: rules))
            if ranks.0 != ranks.1 { return ranks.0 < ranks.1 }
        default:
            break
        }
        return (first.updatedAt, second.id) > (second.updatedAt, first.id)
    }
}
