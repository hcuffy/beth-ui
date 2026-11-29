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

    init(factory: TaskClientFactory, appModel: AppModel, settings: AppSettings) {
        self.factory = factory
        self.appModel = appModel
        self.settings = settings
        store = TasksStore(dependencies: factory.dependencies, seenStorage: TaskSeenStorage())
    }

    func start() {
        store.onNewlyAssigned = { [weak self] items in
            self?.notify(items)
        }
        store.onNewComments = { [weak self] items in
            self?.notifyComments(items)
        }
        NotificationService.shared.delegate.setTaskResponseHandler { [weak self] response in
            self?.handle(response)
        }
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

    private func notifyComments(_ items: [WorkItem]) {
        guard settings.notifyWhenTaskAssigned else { return }
        Task {
            for item in items.prefix(TaskNotifications.individualLimit) {
                await NotificationService.shared.postTaskComment(item)
            }
        }
    }

    private func notify(_ items: [WorkItem]) {
        guard settings.notifyWhenTaskAssigned else { return }
        let relevant = TaskNotifications.notifiableItems(items)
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
