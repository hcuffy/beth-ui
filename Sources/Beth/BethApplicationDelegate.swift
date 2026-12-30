import AppKit
import BethCore

@MainActor
final class BethApplicationDelegate: NSObject, NSApplicationDelegate {
    var shutdownServers: (@MainActor () async -> Void)?
    var installPendingUpdate: (@MainActor () -> Void)?
    var confirmQuit: (@MainActor () -> Bool)?
    private var stabilityTask: Task<Void, Never>?
    private let metricKitReceiver = MetricKitReceiver(recorder: .shared)

    func startupFinished() {
        stabilityTask = Task {
            try? await Task.sleep(for: LaunchSession.stabilityDelay)
            guard !Task.isCancelled else { return }
            AppLaunch.session.markStable()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let confirmQuit, !confirmQuit() { return .terminateCancel }
        guard let shutdownServers else { return .terminateNow }
        Task {
            await ServerShutdown().run(shutdownServers)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        installPendingUpdate?()
        metricKitReceiver.stop()
        markCleanExit()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        metricKitReceiver.start()
        ActivationPolicy.apply()
        NotificationService.shared.installDelegate()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(powerWillTurnOff), name: NSWorkspace.willPowerOffNotification, object: nil)
    }

    @objc private func powerWillTurnOff(_ notification: Notification) {
        markCleanExit()
    }

    private func markCleanExit() {
        stabilityTask?.cancel()
        AppLaunch.session.markCleanExit()
    }
}
