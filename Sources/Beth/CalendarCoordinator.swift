import AppKit
import BethCore
import Foundation

@MainActor
final class CalendarCoordinator {
    static let privacySettingsAddress = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"

    let store: CalendarStore
    var showMeeting: ((String) -> Void)?
    private var wakeObserver: NSObjectProtocol?

    init(store: CalendarStore) {
        self.store = store
    }

    static func makeStore(settings: AppSettings) -> CalendarStore {
        var dependencies = CalendarStoreDependencies(source: EventKitCalendarSource(), poster: UserNotificationReminderPoster())
        dependencies.supervisor = AppLaunch.supervisor
        return CalendarStore(dependencies: dependencies, settings: settings)
    }

    func start() {
        guard wakeObserver == nil else { return }
        NotificationService.shared.delegate.setCalendarResponseHandler { [weak self] response in
            self?.handle(response)
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.store.handleWake() }
        }
        store.startIfEnabled()
    }

    func setEnabled(_ isEnabled: Bool) async {
        await store.setRemindersEnabled(isEnabled)
        if isEnabled, store.accessState == .granted {
            _ = await NotificationService.shared.requestAuthorization()
        }
    }

    func openPrivacySettings() {
        guard let url = URL(string: Self.privacySettingsAddress) else { return }
        NSWorkspace.shared.open(url)
    }

    func join(_ url: URL) {
        guard let trusted = MeetingLinkExtractor.trustedLink(url) else { return }
        NSWorkspace.shared.open(trusted)
    }

    private func handle(_ response: CalendarNotificationResponse) {
        switch response.action {
        case .join:
            guard let address = response.joinUrl, let url = URL(string: address) else { return }
            join(url)
        case .snooze:
            store.snooze(key: response.occurrenceKey)
        case .open:
            showMeeting?(response.occurrenceKey)
        }
    }
}
