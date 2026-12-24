import AppKit
import BethCore
import Foundation

@MainActor
final class FocusCoordinator {
    let store: FocusStore
    let settings: AppSettings
    private let appModel: AppModel
    private let tmetricStore: TMetricStore
    let vacation: VacationCoordinator
    private let speaker = SpokenAlertSpeaker()
    var openMainWindow: (() -> Void)?

    init(factory: SlackClientFactory, appModel: AppModel, settings: AppSettings, tmetricStore: TMetricStore) {
        self.appModel = appModel
        self.settings = settings
        self.tmetricStore = tmetricStore
        store = FocusStore(settings: settings, dependencies: factory.focusDependencies)
        vacation = VacationCoordinator(factory: factory, settings: settings)
    }

    func start() {
        tmetricStore.onTimerReading = { [store] reading in
            Task { await store.receive(reading) }
        }
        store.requestTimerRefresh = { [tmetricStore] in
            await tmetricStore.refreshTimer()
        }
        store.onBackgroundWorkChanged = { [tmetricStore] needsWork in
            if needsWork {
                tmetricStore.startBackgroundPolling()
            } else {
                tmetricStore.stopBackgroundPolling()
            }
        }
        store.onReminder = { [weak self] reminder in
            self?.speak(reminder)
        }
        store.start()
    }

    func tokenChanged() {
        vacation.tokenChanged()
        guard store.isActive else { return }
        store.retry()
    }

    func openInSlack(_ entry: FocusPendingEntry) {
        guard let link = store.link(for: entry), let url = SlackLinkPolicy.openable(link) else { return }
        NSWorkspace.shared.open(url)
    }

    func showInBeth(_ entry: FocusPendingEntry) {
        selectInInbox(entry)
        openMainWindow?()
        ActivationPolicy.bringToFront()
    }

    func selectFirstPending() {
        guard let first = store.pendingEntries.first else {
            appModel.selection = .inbox
            return
        }
        selectInInbox(first)
    }

    private func selectInInbox(_ entry: FocusPendingEntry) {
        appModel.selection = .inbox
        appModel.selectedInboxId = entry.id
    }

    private func speak(_ reminder: FocusReminder) {
        guard
            SpokenAlert.shouldSpeakFocusReminder(isEnabled: settings.focusSpeaksReminders, quietHours: settings.quietHours, now: Date()),
            !VoiceCoordinator.shared.session.phase.isBusy
        else { return }
        let language = settings.preferences.display.voiceLanguage(
            supported: SystemSpeechLocales.identifiers, currentLocale: Locale.current.identifier)
        speaker.speak(reminder.phrase, language: language)
    }
}
