import BethCore

extension TasksCoordinator {
    func scopedItems(_ appModel: AppModel) -> [WorkItem] {
        appModel.tasksScope.apply(to: store.filtered(matching: appModel.filters.tasks))
    }

    func listedSections(_ appModel: AppModel) -> [TaskSection] {
        let tasks = settings.tasks
        let arrangement = TaskArrangement(sort: tasks.sort, isReversed: tasks.isSortReversed, rules: tasks.labelRules)
        let matching = appModel.taskFilter.apply(to: scopedItems(appModel), rules: tasks.labelRules)
        return arrangement.sections(of: matching, isHighlighted: store.needsAttention)
    }
}
