import AppKit

extension VoiceControlCoordinator {
    func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observe(name, on: workspace)
        }
        observe(Notification.Name("com.apple.screenIsLocked"), on: DistributedNotificationCenter.default())
    }

    private func observe(_ name: Notification.Name, on center: NotificationCenter) {
        observers.append(
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemInterrupted() }
            })
    }

    private func systemInterrupted() {
        mode.stop()
        dropPending()
    }
}
