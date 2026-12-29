public struct TaskListStatus {
    public var sourceStates: [TaskSource: TaskSourceState]
    public var hasRefreshed: Bool
    public var health: FeatureHealth

    public init(sourceStates: [TaskSource: TaskSourceState], hasRefreshed: Bool, health: FeatureHealth) {
        self.sourceStates = sourceStates
        self.hasRefreshed = hasRefreshed
        self.health = health
    }

    public var problems: [String] {
        if case .paused = health { return ["Tasks: \(health.statusText)"] }
        return TaskSource.allCases.compactMap { source in
            guard case .failed(let message) = sourceStates[source] else { return nil }
            return "\(source.displayName): \(ControlCharacterSanitizer.singleLine(message))"
        }
    }

    public var emptyMessage: String {
        if !problems.isEmpty { return problems.joined(separator: "\n") }
        if !hasRefreshed || sourceStates.values.contains(.loading) { return "Loading tasks" }
        if sourceStates.values.allSatisfy({ $0 == .notConfigured }) { return "Connect GitHub, GitLab or Linear in Settings." }
        return "No tasks"
    }
}

extension TasksStore {
    public var listStatus: TaskListStatus {
        TaskListStatus(sourceStates: sourceStates, hasRefreshed: lastRefresh != nil, health: supervisor.health(of: .tasks))
    }
}
