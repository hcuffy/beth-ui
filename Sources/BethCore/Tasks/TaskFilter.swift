import Foundation

public enum TaskLabelChoice: Hashable, Sendable {
    case rule(UUID)
    case label(String)
}

public struct TaskFilter: Equatable, Sendable {
    public var sources: Set<TaskSource> = []
    public var projects: Set<String> = []
    public var labels: Set<TaskLabelChoice> = []

    public init() {}

    public var isEmpty: Bool { sources.isEmpty && projects.isEmpty && labels.isEmpty }

    public func apply(to items: [WorkItem], rules: [LabelRule]) -> [WorkItem] {
        items.filter { item in
            (sources.isEmpty || sources.contains(item.source))
                && (projects.isEmpty || projects.contains(item.projectPath ?? ""))
                && (labels.isEmpty || labels.contains { Self.matches($0, item: item, rules: rules) })
        }
    }

    public static func projects(in items: [WorkItem]) -> [String] {
        Set(items.compactMap(\.projectPath)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public static func unmappedLabels(in items: [WorkItem], rules: [LabelRule]) -> [String] {
        let labels = Set(items.flatMap(\.labels)).filter { label in !rules.contains { LabelMatcher.matches($0, label: label) } }
        return labels.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private static func matches(_ choice: TaskLabelChoice, item: WorkItem, rules: [LabelRule]) -> Bool {
        switch choice {
        case .rule(let id): rules.contains { $0.id == id && LabelMatcher.matches($0, item: item) }
        case .label(let name): item.labels.contains(name)
        }
    }
}
