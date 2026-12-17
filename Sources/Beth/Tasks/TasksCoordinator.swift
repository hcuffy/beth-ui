import AppKit
import BethCore
import Foundation

@MainActor
final class TasksCoordinator {
    let store: TasksStore
    let factory: TaskClientFactory
    private let appModel: AppModel
    let settings: AppSettings
    var openMainWindow: (() -> Void)?
    private var editors: [String: TaskEditorModel] = [:]
    private var assistants: [String: TaskAssistantModel] = [:]

    init(factory: TaskClientFactory, appModel: AppModel, settings: AppSettings) {
        self.factory = factory
        self.appModel = appModel
        self.settings = settings
        store = TasksStore(dependencies: factory.dependencies, seenStorage: TaskSeenStorage(), firstSeenStorage: TaskFirstSeenStorage())
    }

    func start() {
        store.onNewlyAssigned = { [weak self] items in
            self?.notify(items)
        }
        store.onItemsChanged = { [weak self] changes in
            self?.notifyLabels(changes)
        }
        store.onNewComments = { [weak self] items in
            self?.notifyComments(items)
        }
        NotificationService.shared.delegate.setTaskResponseHandler { [weak self] response in
            self?.handle(response)
        }
        store.startBackgroundPolling()
    }

    private func handle(_ response: TaskNotificationResponse) {
        let item = store.items.first { $0.id == response.itemId }
        switch (response.action, item) {
        case (.open, let item?):
            openInBrowser(item)
        case (.start, let item?) where item.kind == .issue:
            showInBeth(itemId: item.id)
            beginStart(item)
        default:
            showInBeth(itemId: response.itemId)
        }
    }

    func showInBeth(itemId: String?) {
        appModel.selection = .tasks
        if let itemId { appModel.selectedTaskId = itemId }
        openMainWindow?()
        ActivationPolicy.bringToFront()
    }

    func showInBeth(scope: TaskScope) {
        appModel.tasksScope = scope
        showInBeth(itemId: nil)
    }

    func openInBrowser(_ item: WorkItem) {
        guard let url = TaskLinkPolicy.browserUrl(item.url) else { return }
        NSWorkspace.shared.open(url)
    }

    func copyLink(_ item: WorkItem) {
        guard let url = TaskLinkPolicy.browserUrl(item.url) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func beginStart(_ item: WorkItem) {
        guard item.kind == .issue else { return }
        appModel.startTaskItem = item
    }

    func markRead(_ item: WorkItem) async -> String? {
        await store.markRead(item)?.message
    }

    func editor(for item: WorkItem) -> TaskEditorModel {
        if let existing = editors[item.id] { return existing }
        let dependencies = TaskEditorDependencies(
            makeClient: { [factory] in factory.client(for: item.source) as? any TaskEditingClient },
            onChanged: { [store] in await store.refresh() })
        let editor = TaskEditorModel(item: item, dependencies: dependencies)
        editors[item.id] = editor
        return editor
    }

    func assistant(for item: WorkItem) -> TaskAssistantModel {
        if let existing = assistants[item.id] { return existing }
        let assistant = TaskAssistantModel()
        assistants[item.id] = assistant
        return assistant
    }

    private func notifyComments(_ items: [WorkItem]) {
        guard settings.notifyWhenTaskAssigned else { return }
        Task {
            for item in items.prefix(TaskNotifications.individualLimit) {
                await NotificationService.shared.postTaskComment(item)
            }
        }
    }

    private func notifyLabels(_ changes: [WorkItemChange]) {
        let alerts = LabelAlerts.alerts(for: changes, rules: settings.tasks.labelRules)
        guard !alerts.isEmpty else { return }
        Task {
            for alert in alerts.prefix(TaskNotifications.individualLimit) {
                await NotificationService.shared.postTaskLabel(alert)
            }
            if alerts.count > TaskNotifications.individualLimit {
                await NotificationService.shared.postTaskLabelSummary(extraCount: alerts.count - TaskNotifications.individualLimit)
            }
        }
    }

    private func notify(_ items: [WorkItem]) {
        guard settings.notifyWhenTaskAssigned else { return }
        let relevant = TaskNotifications.notifiableItems(items).filter { !LabelAlerts.hasAlert($0, rules: settings.tasks.labelRules) }
        guard !relevant.isEmpty else { return }
        Task {
            for item in relevant.prefix(TaskNotifications.individualLimit) {
                await NotificationService.shared.postTask(item)
            }
            if relevant.count > TaskNotifications.individualLimit {
                await NotificationService.shared.postTaskSummary(extraCount: relevant.count - TaskNotifications.individualLimit)
            }
        }
    }
}
