import BethCore

extension TasksCoordinator {
    func scopedItems(_ appModel: AppModel) -> [WorkItem] {
        appModel.tasksScope.apply(to: store.filtered(matching: appModel.filters.tasks))
    }

    func matchingItems(_ items: [WorkItem], _ appModel: AppModel) -> [WorkItem] {
        appModel.taskFilter.apply(to: items, rules: settings.tasks.labelRules)
    }

    func listedSections(_ appModel: AppModel) -> [TaskSection] {
        sections(of: matchingItems(scopedItems(appModel), appModel))
    }

    func sections(of matching: [WorkItem]) -> [TaskSection] {
        let tasks = settings.tasks
        let arrangement = TaskArrangement(sort: tasks.sort, isReversed: tasks.isSortReversed, rules: tasks.labelRules)
        return arrangement.sections(of: matching, isHighlighted: store.needsAttention)
    }
}
