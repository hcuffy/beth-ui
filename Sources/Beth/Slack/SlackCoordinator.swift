import AppKit
import BethCore
import Foundation

@MainActor
final class SlackCoordinator {
    let store: SlackStore
    let settings: AppSettings
    private let appModel: AppModel
    var openMainWindow: (() -> Void)?

    init(factory: SlackClientFactory, appModel: AppModel, settings: AppSettings) {
        self.appModel = appModel
        self.settings = settings
        store = SlackStore(dependencies: factory.dependencies, seenStorage: SlackSeenStorage())
    }

    func start() {
        store.onNewMessages = { [weak self] messages in
            self?.notify(messages)
        }
        NotificationService.shared.delegate.setSlackResponseHandler { [weak self] response in
            self?.openFromNotification(link: response.link)
        }
        store.startBackgroundPolling()
    }

    var faultActions: FaultActions {
        FaultActions(retry: { [store] in await store.refresh() }, openSettings: { [weak self] in self?.openSettings() })
    }

    func openSettings() {
        appModel.settingsTab = .accounts
        appModel.selection = .settings
        openMainWindow?()
        ActivationPolicy.bringToFront()
    }

    func showInBeth(itemId: String?) {
        appModel.selection = .slack
        if let itemId { appModel.selectedSlackId = itemId }
        openMainWindow?()
        ActivationPolicy.bringToFront()
    }

    func openInSlack(_ item: SlackItem) {
        guard let url = SlackLinkPolicy.openable(item.link) else { return }
        markSeen(item)
        NSWorkspace.shared.open(url)
    }

    func copyLink(_ item: SlackItem) {
        guard let url = SlackLinkPolicy.openable(item.link) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func markSeen(_ item: SlackItem) {
        guard case .mention(let mention) = item else { return }
        store.markSeen(mention)
    }

    private func openFromNotification(link: String?) {
        guard let link, let url = URL(string: link), let openable = SlackLinkPolicy.openable(url) else { return }
        if let mention = store.mentions.first(where: { $0.link == openable }) { store.markSeen(mention) }
        NSWorkspace.shared.open(openable)
    }

    private func notify(_ messages: [SlackNewMessage]) {
        guard settings.notifyOnSlack else { return }
        let showsPreview = settings.slackNotificationPreview
        Task {
            for message in messages.prefix(SlackNotifications.individualLimit) {
                await NotificationService.shared.postSlack(message, showsPreview: showsPreview)
            }
            if messages.count > SlackNotifications.individualLimit {
                await NotificationService.shared.postSlackSummary(extraCount: messages.count - SlackNotifications.individualLimit)
            }
        }
    }
}
